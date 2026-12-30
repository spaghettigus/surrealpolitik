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
  public let line: String

  public init(ideology: Ideology, loyaltyTier: LoyaltyTier, line: String) {
    self.ideology = ideology
    self.loyaltyTier = loyaltyTier
    self.line = line
  }
}

/// Post-turn punchline delivered on stage during Reveal.
public struct RevealPunchline: Codable, Hashable, Sendable {
  public let speaker: RelativeWinner
  public let loyaltyTier: LoyaltyTier?
  public let line: String

  public init(speaker: RelativeWinner, loyaltyTier: LoyaltyTier?, line: String) {
    self.speaker = speaker
    self.loyaltyTier = loyaltyTier
    self.line = line
  }
}

/// Pure, deterministic 1920s debate-stage rebuttals and reveal punchlines.
/// Never inspects unrevealed opponent moves.
public enum DebateResponses {
  /// Computes a candidate's overall party alignment as the circular median of their 5 category bases,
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

  /// Deterministically builds a live rebuttal preview using only public and own-seat information.
  public static func previewResponse(
    prompt: DebatePrompt,
    selectedIdeology: Ideology,
    yourCategoryBase: Ideology,
    yourOverallAlignment: Ideology,
    opponentPublicCategoryBase: Ideology,
    lastRevealedTurn: VisibleTurnResolution?,
    turnIndex: Int
  ) -> CandidateRebuttal {
    let tier = LoyaltyTier.tier(pick: selectedIdeology, categoryBase: yourCategoryBase)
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
    return CandidateRebuttal(ideology: selectedIdeology, loyaltyTier: tier, line: baseLine)
  }

  /// Deterministically builds the post-turn reveal punchline for the winning candidate (or tie).
  public static func revealResponse(
    prompt: DebatePrompt,
    resolution: VisibleTurnResolution,
    yourOverallAlignment: Ideology,
    opponentOverallAlignment: Ideology
  ) -> RevealPunchline {
    let seed = stableHash(
      promptId: prompt.id,
      ideology: resolution.yourMove ?? resolution.yourBase,
      categoryBase: resolution.yourBase,
      overallAlignment: yourOverallAlignment,
      opponentBase: opponentOverallAlignment,
      turnIndex: resolution.turnIndex
    )

    switch resolution.winner {
    case .none:
      if resolution.yourMove == nil && resolution.opponentMove == nil {
        return RevealPunchline(
          speaker: .none,
          loyaltyTier: nil,
          line: "Both lecterns fell silent! Not a single ballot hit the box."
        )
      }
      let tieLine = pickLine(from: tieDeadlockLines, seed: seed) ?? tieDeadlockLines[0]
      return RevealPunchline(speaker: .none, loyaltyTier: nil, line: tieLine)

    case .you:
      guard let yourMove = resolution.yourMove else {
        return RevealPunchline(
          speaker: .you,
          loyaltyTier: nil,
          line: "The rival missed the gavel, and the floor is yours."
        )
      }
      let winTier = LoyaltyTier.tier(pick: yourMove, categoryBase: resolution.yourBase)
      let loserBetrayed =
        resolution.opponentMove.map {
          LoyaltyTier.tier(pick: $0, categoryBase: resolution.opponentBase) == .betrayal
        } ?? false

      if resolution.opponentMove == nil {
        return RevealPunchline(
          speaker: .you,
          loyaltyTier: winTier,
          line: "My rival froze at the podium while I carried the chamber!"
        )
      }
      if winTier == .betrayal {
        let variants = lines(for: prompt, ideology: yourMove, tier: .betrayal)
        let line =
          pickLine(from: variants, seed: seed)
          ?? "I betrayed my own base and still stole the floor!"
        return RevealPunchline(speaker: .you, loyaltyTier: .betrayal, line: line)
      }
      if loserBetrayed {
        let line =
          pickLine(from: loserBetrayalTaunts, seed: seed) ?? loserBetrayalTaunts[0]
        return RevealPunchline(speaker: .you, loyaltyTier: winTier, line: line)
      }
      let variants = lines(for: prompt, ideology: yourMove, tier: winTier)
      let line =
        pickLine(from: variants, seed: seed)
        ?? fallbackLine(category: prompt.category, ideology: yourMove, tier: winTier)
      return RevealPunchline(speaker: .you, loyaltyTier: winTier, line: line)

    case .opponent:
      guard let oppMove = resolution.opponentMove else {
        return RevealPunchline(
          speaker: .opponent,
          loyaltyTier: nil,
          line: "You missed the bell, and the rival took the floor."
        )
      }
      let winTier = LoyaltyTier.tier(pick: oppMove, categoryBase: resolution.opponentBase)
      let loserBetrayed =
        resolution.yourMove.map {
          LoyaltyTier.tier(pick: $0, categoryBase: resolution.yourBase) == .betrayal
        } ?? false

      if resolution.yourMove == nil {
        return RevealPunchline(
          speaker: .opponent,
          loyaltyTier: winTier,
          line: "No ballot from your lectern? I will gladly take the applause!"
        )
      }
      if winTier == .betrayal {
        let variants = lines(for: prompt, ideology: oppMove, tier: .betrayal)
        let line =
          pickLine(from: variants, seed: seed)
          ?? "Shameless heresy, yet the gallery applauds my ambush!"
        return RevealPunchline(speaker: .opponent, loyaltyTier: .betrayal, line: line)
      }
      if loserBetrayed {
        let line =
          pickLine(from: loserBetrayalTaunts, seed: seed) ?? loserBetrayalTaunts[0]
        return RevealPunchline(speaker: .opponent, loyaltyTier: winTier, line: line)
      }
      let variants = lines(for: prompt, ideology: oppMove, tier: winTier)
      let line =
        pickLine(from: variants, seed: seed)
        ?? fallbackLine(category: prompt.category, ideology: oppMove, tier: winTier)
      return RevealPunchline(speaker: .opponent, loyaltyTier: winTier, line: line)
    }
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
    "We shouted the exact same slogan! The stenographer just snapped her pencil.",
    "Identical stances! Both podiums are now legally stuck in a draw.",
    "Great minds plagiarize alike, and neither of us gets a half-point!",
    "A dead heat! The chandelier votes to adjourn without applause.",
  ]

  private static let loserBetrayalTaunts: [String] = [
    "You sold out your own base and STILL lost the podium! Tragic!",
    "A shameless betrayal for zero points? Your donors want their spats back!",
    "All that ideological treason, and you walked away empty-handed!",
    "You abandoned your voters just to hand me the applause!",
  ]

  private static func fallbackLine(
    category: TopicCategory,
    ideology: Ideology,
    tier: LoyaltyTier
  ) -> String {
    let topic = category.shortName.lowercased()
    switch tier {
    case .trueBeliever:
      return "True \(ideology.displayName) gospel on \(topic)! Double my applause!"
    case .pivot:
      return "A clever \(ideology.displayName) pivot on \(topic) keeps the gallery guessing."
    case .betrayal:
      return "My voters will riot over this \(ideology.displayName) heresy on \(topic)!"
    }
  }

  // MARK: - Complete 30 Prompts × 5 Ideologies × 3 Loyalty Tiers Matrix

  public static let catalog: [String: [Ideology: ResponseTiers]] = [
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
        trueBeliever: ["Let public airships dock on the opera roof and drop free balcony seats!"],
        pivot: ["Open the opera spire to workers' dirigibles once the fat cats leave."],
        betrayal: ["My opera patrons are gasping as I invite airship crews onto the roof!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Approve quiet midnight berths with muffled propellers and noise meters!"],
        pivot: ["Permit airship mooring after the final aria under strict city permits."],
        betrayal: ["I vowed to ban all noise, yet now I am licensing midnight dirigibles!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Allow silent mooring on non-matinee nights, one dirigible at a time."],
        pivot: ["Build a side mast two blocks away so sopranos and pilots share peace."],
        betrayal: ["My zealots want total war, so I am bravely proposing a side mast!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Keep noisy gasbags off our sacred opera spire! Use the municipal pier!"],
        pivot: ["Ban midnight docking until insurers cover every chandelier below."],
        betrayal: ["I loved sky-chaos yesterday, yet tonight I am guarding chandeliers!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Shoot down any airship insolent enough to cast a shadow on Verdi!"],
        pivot: ["The opera spire belongs to grand patrons, not airborne riffraff."],
        betrayal: ["I betrayed my gentle base to threaten dirigibles over opera turf!"]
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
        trueBeliever: ["Tax adverbs? Abolish wire monopolies and let workers wire poetry free!"],
        pivot: ["Tax only pompous corporate memos and leave fiery dispatches untaxed!"],
        betrayal: ["My censors are choking as I scream for free, wildly dramatic wires!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "A tiny luxury fee on excessive adverbs funds faster rural telegraph lines!"
        ],
        pivot: ["Cap dramatic modifiers per wire with a plain-speech rebate for clerks."],
        betrayal: ["I swore I hated word taxes, yet now I am auditing fervent adverbs!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Give every telegram three free adverbs and charge a penny after that."],
        pivot: ["Tax urgent commercial hyperbole while sparing heartfelt family wires."],
        betrayal: ["My base wanted a bonfire, and I handed them a three-adverb allowance!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Keep the taxman out of our grammar! Free speech needs no adverb tariff!"],
        pivot: ["Charge by total wire length, never by a clerk's taste in adjectives."],
        betrayal: ["I drafted the grammar tax myself, yet tonight I am shredding it!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Close the noisy telegraph offices! Serious edicts travel by wax-sealed horse!"
        ],
        pivot: ["Restrict provincial wires to plain royal decrees without melodrama."],
        betrayal: ["My modern voters are stunned as I swap telegraphs for wax-sealed horses!"]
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
        trueBeliever: ["Blow a whole brass band on the floor until the gilded crooks surrender!"],
        pivot: ["Fine only aristocratic huffs and let weary workers sigh as loud as thunder!"],
        betrayal: ["My quiet elders are shaking as I invite a marching tuba onto the floor!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "Calibrate the acoustic horns fairly so every melodramatic sigh funds parks!"
        ],
        pivot: ["Post clear decibel charts in parliament so speakers know the exact fee."],
        betrayal: ["I mocked sigh fines, yet now I am calibrating brass decibel meters!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Give each senator two free theatrical sighs before the clerks bill a cent."
        ],
        pivot: ["Fine tuba-level groans only during budget votes, never during tributes."],
        betrayal: ["My base wanted pure drama, and I rationed them two polite sighs!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["A solemn sigh is a statesman's right! Toss the clerks' acoustic horns!"],
        pivot: ["Enforce decorum with the Speaker's gavel, not petty brass sound-taxes."],
        betrayal: ["I demanded strict floor fines, yet tonight I am defending grand sighs!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Fine any commoner who breathes audibly while a noble lord is speaking!"],
        pivot: ["Restore marble silence in the chamber and eject noisy upstarts at once."],
        betrayal: ["My rowdy voters are gasping as I outlaw breathing during noble speeches!"]
      ),
    ],

    // MARK: Celestial Customs
    "eclipse-toll": [
      .radical: ResponseTiers(
        trueBeliever: ["The sky belongs to everybody! Smash the toll booths and hand out glass!"],
        pivot: ["Charge rooftop tycoons double and let street crowds watch totality free!"],
        betrayal: ["My customs officers are reeling as I smash their eclipse toll booths!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["A modest smoked-glass stamp funds free eye shields and civic telescopes!"],
        pivot: ["Waive the eclipse stamp for students while licensing grand viewing decks."],
        betrayal: ["I hated sky taxes yesterday, yet now I am printing smoked-glass stamps!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Charge a penny stamp on prime observatory roofs and keep sidewalks free."],
        pivot: ["Keep viewing free and collect a small vendor fee from glass peddlers."],
        betrayal: ["My purists want blood, and I am haggling over a penny rooftop stamp!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Never tax a citizen for looking up! Cut customs waste on the ground!"],
        pivot: ["Keep the eclipse untaxed and let private clubs sell their own seats."],
        betrayal: ["I pitched sky revenue all week, yet tonight I am axing the eclipse toll!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Only the Royal Astronomer may view an eclipse; lock the shutters below!"],
        pivot: ["Levy a crown tithe on celestial omens before rabble panic in the square."],
        betrayal: ["My free-sky base is stunned as I lock shutters for the Royal Astronomer!"]
      ),
    ],
    "moonlight-excise": [
      .radical: ResponseTiers(
        trueBeliever: ["Taxing moonlight is highway robbery! Seize the port and share the silver!"],
        pivot: ["Exempt workers' tenements and bill only glass-roofed palace conservatories!"],
        betrayal: ["My port officials are choking as I tell roofs to boycott lunar duty!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["A transparent moonlight excise on luxury spas funds public observatories!"],
        pivot: ["Measure commercial lunar harvest fairly while sparing backyard stargazers."],
        betrayal: ["I mocked lunar customs, yet now I am auditing luxury moonlit spas!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Tax bottled moonlight exports at the pier, never beams hitting rooftops."],
        pivot: ["Cap port inspections at full moons so astronomers sleep half the month."],
        betrayal: ["My base hates half-measures, yet I am taxing only bottled moonlight!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["The port authority cannot meter the moon! End this bureaucratic lunacy!"],
        pivot: ["Keep customs focused on cargo crates and leave silver beams untouched."],
        betrayal: ["I defended every excise until today, when I told customs to drop the moon!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["All nocturnal luminescence is Crown property! Pay the silver beam tithe!"],
        pivot: ["Grant hereditary harbor charters to collect lunar dues from foreign ships."],
        betrayal: ["My modern voters are horrified as I declare moonlight Crown property!"]
      ),
    ],
    "comet-quarantine": [
      .radical: ResponseTiers(
        trueBeliever: ["Open the skies and waltz wildly in the stardust! Quarantines kill joy!"],
        pivot: ["Quarantine stiff inspectors instead and let neighborhoods dance at dusk!"],
        betrayal: ["My cautious elders are fainting as I urge everyone to waltz in stardust!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["A fourteen-day stardust check with free waltz clinics keeps ankles safe!"],
        pivot: ["Screen bright comet tails briefly while keeping rooftop cafes open."],
        betrayal: ["I mocked health boards, yet now I am quarantining sparkles for safety!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Hold a three-day comet watch and ban only reckless three-quarter spins."],
        pivot: ["Quarantine glowing dust clouds without cancelling regular parlor dances."],
        betrayal: ["My firebrands wanted a frenzy, and I offered a polite three-day watch!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "Enforce the full fourteen-day quarantine! Eccentric waltzes wreck posture!"
        ],
        pivot: ["Keep starry imports sealed at port until sober doctors clear the air."],
        betrayal: ["I championed wild waltzes all week, yet now I am sealing the harbor!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Comets are dire omens! Bar the city gates and forbid all dancing!"],
        pivot: ["Quarantine the entire sky for a month and summon the cathedral bells."],
        betrayal: ["My joyful base is gasping as I bar the gates and outlaw dancing!"]
      ),
    ],
    "cloud-anchorage": [
      .radical: ResponseTiers(
        trueBeliever: ["Bill a cloud? Tear up the harbor manifests and let rain fall free!"],
        pivot: ["Fine smog from tycoon smokestacks, never honest cumulus drifting past!"],
        betrayal: ["My harbor masters are livid as I rip up their fluffy cloud invoices!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Collect modest cumulus anchorage dues to fund public umbrella racks!"],
        pivot: ["Ask lingering noon clouds for tidy weather manifests, not heavy fines."],
        betrayal: ["I laughed at cloud fees, yet now I am drafting neat cumulus manifests!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Give harbor clouds two hours of free shade before charging wharfage."],
        pivot: ["Bill only dense stormbanks blocking ships and wave fluffy puffs onward."],
        betrayal: ["My extremists are groaning at my two-hour free cloud parking rule!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["No cloud lingers past noon without paying its fair coastal wharf fee!"],
        pivot: ["Enforce strict harbor manifests so loitering fog respects port schedules."],
        betrayal: ["I mocked red tape all term, yet suddenly I am billing loitering clouds!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Only clouds bearing the Admiral's pennant may anchor over our bay!"],
        pivot: ["Drive foreign cumulus back to sea with coastal cannon salutes at noon."],
        betrayal: ["My peaceful voters are stunned as I fire cannons at foreign cumulus!"]
      ),
    ],
    "aurora-permit": [
      .radical: ResponseTiers(
        trueBeliever: ["Shred the sky ribbons! Let northern lights riot across every tenement!"],
        pivot: ["Give free shimmer permits to every rooftop and tax only grand galas!"],
        betrayal: ["My regulators are choking as I cheer for unlicensed northern lights!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Issue fast digital-telegraph aurora ribbons so skies shimmer responsibly!"],
        pivot: ["Register major solar curtains while exempting faint midnight glows."],
        betrayal: ["I swore off permits, yet now I am stamping official aurora ribbons!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Require ribbons only for crimson auroras and let gentle green glows free."],
        pivot: ["Post a simple seasonal sky license instead of nightly paperwork."],
        betrayal: ["My base demanded passion, and I negotiated color-coded sky ribbons!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Countersign every northern shimmer! Unlicensed auroras spook the horses!"],
        pivot: ["Keep the ribbon registry tidy so nocturnal displays respect curfew."],
        betrayal: ["I praised wild skies yesterday, yet tonight I am ticketing auroras!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["The northern sky shimmers only by royal decree on coronation nights!"],
        pivot: ["Confiscate unauthorized celestial ribbons and restore dark, sober skies."],
        betrayal: ["My dreamers are appalled as I restrict auroras to coronation nights!"]
      ),
    ],
    "shooting-star-deposit": [
      .radical: ResponseTiers(
        trueBeliever: ["Smash the wish monopoly! Every worker gets free stars and zero receipts!"],
        pivot: ["Charge mansion rooftops for wishes and keep fire-escape stars free!"],
        betrayal: ["My treasury clerks are weeping as I abolish brass wishing deposits!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["A refundable brass deposit stops wish hoarding and funds rooftop benches!"],
        pivot: ["Issue instant wish receipts with full refunds if a comet fizzles out."],
        betrayal: ["I mocked wish clerks, yet now I am championing refundable star receipts!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Keep small personal wishes free and ask a deposit on grand miracles."],
        pivot: ["Refund the brass token at dawn so honest wishers never lose a coin."],
        betrayal: ["My zealots want extremes, and I am refunding star tokens at dawn!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["No brass receipt, no rooftop wish! Fiscal order starts in the heavens!"],
        pivot: ["Keep the wishing ledger balanced with modest refundable star deposits."],
        betrayal: ["I wished on free stars all week, yet tonight I demand brass receipts!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Commoners have no business wishing on stars! Reserve meteors for peers!"],
        pivot: ["Require a stamped heraldic seal before any citizen petitions the sky."],
        betrayal: ["My voters are fainting as I reserve falling stars for titled peers!"]
      ),
    ],
    "accordion-interest-rates": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Smash the banker's bellows! Let workers set zero interest by street chorus!"
        ],
        pivot: ["Let credit unions squeeze the treasury accordion instead of marble vaults!"],
        betrayal: ["My central bankers are fainting as I hand the rate bellows to the crowd!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "A nimble brass accordion keeps credit lively and markets waltzing in time!"
        ],
        pivot: ["Pair musical rate adjustments with clear quarterly sheet music for shops."],
        betrayal: ["I demanded dull ledgers all week, yet now I am humming rate waltzes!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Tune interest by half a bellows once a quarter and spare our eardrums."],
        pivot: ["Allow ceremonial accordion cues only when inflation drifts off key."],
        betrayal: ["My fiery base wanted drama, and I proposed a gentle quarterly chord!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Sound currency is no polka! Lock interest rates to sober granite tables!"],
        pivot: ["Keep the central bank silent and limit brass bellows to parade floats."],
        betrayal: ["I cheered musical finance yesterday, yet tonight I am banning accordions!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Silence the treasury minstrels! Return interest to royal parchment decrees!"
        ],
        pivot: ["Confiscate every central bank instrument and restore austere gold silence."],
        betrayal: ["My lively voters are stunned as I outlaw every treasury accordion!"]
      ),
    ],
    "velvet-tax-receipts": [
      .radical: ResponseTiers(
        trueBeliever: ["Feed the tax code to the furnace! Let working folk eat the rich's audits!"],
        pivot: ["Hand out free licorice stubs to renters and audit only velvet mansions!"],
        betrayal: ["My stern auditors are gagging as I cheer for chewed-up tax ledgers!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Edible licorice receipts make civic filing sweeter and cut paper waste!"],
        pivot: ["Print carbon copies on plain linen while offering sweet stubs at desks."],
        betrayal: ["I mocked novelty stationery, yet now I am sampling licorice tax forms!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Offer licorice receipts for minor fines and keep real deeds on paper."],
        pivot: ["Let citizens pick either crisp parchment or a modest anise voucher."],
        betrayal: ["My purists demanded principles, and I negotiated flavored tax stubs!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["A ledger is sacred ink, not candy! Tax receipts belong in iron safes!"],
        pivot: ["Forbid edible vouchers so nobody swallows three years of arrears."],
        betrayal: ["I loved sweet bureaucracy all week, yet tonight I demand dry parchment!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Tax stamps should be hammered into lead, never chewed by cheeky clerks!"],
        pivot: ["Outlaw confectionary filings and restore heavy wax-sealed treasury rolls."],
        betrayal: ["My festive crowd is booing as I demand lead-stamped tax receipts!"]
      ),
    ],
    "monogrammed-nickel": [
      .radical: ResponseTiers(
        trueBeliever: ["Melt the mayor's vanity coins! Stamp the nickel with a clenched wrench!"],
        pivot: ["Put factory hands on small change instead of another winking politician!"],
        betrayal: ["My city hall pals are gasping as I demand melting the mayor's nickels!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["A winking nickel keeps coins circulating briskly through corner cafes!"],
        pivot: ["Rotate playful civic portraits each term so pocket change stays lively."],
        betrayal: ["I scorned vanity coinage, yet now I am backing the winking nickel!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Mint a limited festive batch of winking nickels and keep regular coins."],
        pivot: ["Let the mayor wink on holiday tokens while workaday change stays plain."],
        betrayal: ["My firebrands want a fight, and I split the mint down the middle!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Dignified coinage never winks! Keep stern profiles on our honest metal!"],
        pivot: ["Preserve classical reliefs so merchants take our currency seriously."],
        betrayal: ["I grinned at the winking coin mockup, yet now I demand stern profiles!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Only crowned ancestors belong on metal! Ban the mayor's impudent wink!"],
        pivot: ["Recall every novelty nickel and strike solemn heraldic crests instead."],
        betrayal: ["My cheerful base is groaning as I recall the winking mayor nickels!"]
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
        trueBeliever: ["Load the cannons with unpaid rent bills and shower the square in joy!"],
        pivot: ["Turn civic cannons into free neighborhood festivals instead of dull drains!"],
        betrayal: ["My sanitation captains are sobbing as I cheer for confetti cannons!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Brass confetti cannons lift spirits and turn gray drizzles into galas!"],
        pivot: ["Use rain-melting paper confetti so gutters stay clear after the cheer."],
        betrayal: ["I promised practical drains, yet now I am ordering brass confetti guns!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Keep proper rain gutters and fire confetti cannons only on holidays."],
        pivot: ["Mount one festive cannon per plaza while leaving storm drains intact."],
        betrayal: ["My base wanted total spectacle, and I saved the storm drains first!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Gutters carry rainwater, not party scraps! Keep brass cannons off roofs!"],
        pivot: ["Spend drainage funds on clean pipes rather than soggy ticker tape."],
        betrayal: ["I cheered rooftop confetti all week, yet tonight I am defending gutters!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: [
          "Ban frivolous confetti cannons! Public streets are for order, not revelry!"
        ],
        pivot: ["Reserve ceremonial salutes for marshals and sweep every scrap at dawn."],
        betrayal: ["My carnival voters are stunned as I ban every plaza confetti cannon!"]
      ),
    ],
    "echo-licensing": [
      .radical: ResponseTiers(
        trueBeliever: ["Shout twice as loud for free! Nobody puts a brass meter on human lungs!"],
        pivot: ["License echoing opera boxes and leave street-corner singers untaxed!"],
        betrayal: ["My acoustic wardens are fuming as I rip up every plaza echo license!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Fair echo permits fund plaza benches and keep midnight arias harmonious!"],
        pivot: ["Allow three free bounces for amateurs and license loud commercial horns."],
        betrayal: ["I mocked sound permits, yet now I am backing tidy plaza echo stamps!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Cap echoes only after ten at night and leave daytime plazas lively."],
        pivot: ["Post polite acoustic signs instead of fining every enthusiastic tenor."],
        betrayal: ["My hardliners want a crackdown, and I offered polite evening signs!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Two echoes are plenty! License every extra bounce to preserve peace!"],
        pivot: ["Enforce strict acoustic wardens so grand plazas stay crisp and civil."],
        betrayal: ["I belted free arias yesterday, yet tonight I am ticketing extra echoes!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Silence the plazas entirely! Only cathedral bells may echo by decree!"],
        pivot: ["Outlaw unlicensed street acoustics and fine every unapproved crescendo."],
        betrayal: ["My opera fans are horrified as I silence every plaza echo by decree!"]
      ),
    ],
    "megaphone-quiet-hour": [
      .radical: ResponseTiers(
        trueBeliever: ["Smuggle brass megaphones to the factory floor and declare paid naps!"],
        pivot: ["Mandate afternoon rest for workers without clerks bellowing lullabies!"],
        betrayal: ["My clocktower heralds are stunned as I hand their megaphones to workers!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["A cheerful megaphone lullaby unites the city in healthy afternoon rest!"],
        pivot: ["Keep tower chimes soft and broadcast gentle melodies for weary clerks."],
        betrayal: ["I ridiculed loud lullabies, yet now I am tuning the nap megaphones!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Ring one soft bell at two o'clock instead of shouting through brass horns."
        ],
        pivot: ["Try quiet-hour chimes in park wards before wiring every clocktower."],
        betrayal: ["My radicals wanted spectacle, and I chose one quiet two-o'clock bell!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Shouting lullabies wakes the whole ward! Keep afternoon work brisk!"],
        pivot: ["Leave naps to private parlors and keep civic towers strictly silent."],
        betrayal: ["I praised tower lullabies all week, yet now I am muting the heralds!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Afternoon naps breed sloth! Replace lullabies with brisk march bugles!"],
        pivot: ["Ban civic megaphone naps and summon citizens back to upright duty."],
        betrayal: ["My sleepy base is groaning as I swap their lullabies for march bugles!"]
      ),
    ],
    "wax-seal-weight-limit": [
      .radical: ResponseTiers(
        trueBeliever: [
          "Melt every ministerial wax brick! Burn the red tape and free the couriers!"
        ],
        pivot: ["Cap heavy seals so messengers stop hauling twenty pounds of pomp!"],
        betrayal: ["My grand chancellors are weeping as I melt their prized wax bricks!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: [
          "A teacup weight limit saves courier wrists and modernizes city dispatches!"
        ],
        pivot: ["Use neat embossed stamps daily and save heavy wax for state treaties."],
        betrayal: ["I adored grand wax bricks, yet now I am backing teacup-sized seals!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Cap routine seals at one teacup and allow double weight for charters."],
        pivot: ["Weigh seals only on express pouches so ceremonial scrolls stay grand."],
        betrayal: ["My purists demanded a sweep, and I invented a two-tier wax scale!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Weighty laws deserve weighty wax! Trim courier bags, not state seals!"],
        pivot: ["Keep traditional brass-rimmed seals so official edicts command awe."],
        betrayal: ["I pitied sore couriers yesterday, yet tonight I defend heavy wax seals!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Pile on the wax! A decree lighter than a paving stone commands no fear!"],
        pivot: ["Hire sturdier liverymen rather than shrinking ancestral ministerial seals."],
        betrayal: ["My couriers are gasping as I demand paving-stone wax seals!"]
      ),
    ],
    "teacup-quorum": [
      .radical: ResponseTiers(
        trueBeliever: ["Throw out absentee teacups! If a deputy skips the floor, dock their pay!"],
        pivot: ["Count live voices, not warm porcelain left behind by clubroom loungers!"],
        betrayal: ["My salon whips are choking as I smash their absentee teacup quorum!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Counting warm teacups keeps brisk reform bills moving past petty delays!"],
        pivot: ["Allow a ten-minute saucer grace period while deputies step to the hall."],
        betrayal: ["I mocked porcelain proxies, yet now I am counting warm teacups!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Count teacups only for routine adjournments, never for real votes."],
        pivot: ["Require a signed coaster if a deputy steps out for five minutes."],
        betrayal: ["My hardliners want outrage, and I proposed a signed coaster rule!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: [
          "A saucer cannot debate the budget! Quorum requires chairs filled in person!"
        ],
        pivot: ["Ban china proxies and enforce crisp roll calls on every chamber bill."],
        betrayal: ["I defended warm saucers all week, yet tonight I demand live roll calls!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Empty teacups are parliamentary decay! Lock the doors until all attend!"],
        pivot: ["Forbid refreshments in the chamber and summon every truant by gavel."],
        betrayal: ["My parlor allies are appalled as I lock the chamber doors on them!"]
      ),
    ],
    "stovepipe-filing-cabinet": [
      .radical: ResponseTiers(
        trueBeliever: ["Empty the stovepipe hats in the street! Open every secret city charter!"],
        pivot: ["Put public charters in free reading rooms, never on top of silk hats!"],
        betrayal: ["My hat-wearing archivists are pale as I demand open public shelves!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Wearable stovepipe ledgers bring nimble amendments right to the floor!"],
        pivot: ["Let express clerks carry light copies in hats while originals stay flat."],
        betrayal: ["I called hat filing absurd, yet now I am fitting tall charter hats!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Keep main charters in oak drawers and let pages tuck memos in hats."],
        pivot: ["Permit stovepipe storage only for short bills under twelve inches tall."],
        betrayal: ["My crowd wanted drama, and I measured hat-brim filing limits!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["City charters belong in bolted oak cabinets, not gusty silk millinery!"],
        pivot: ["One harbor breeze would scatter our tax roll across three rooftops."],
        betrayal: ["I praised nimble hat clerks yesterday, yet now I demand oak cabinets!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Stuffing state law into haberdashery is treason! Seal the iron vaults!"],
        pivot: ["Ban wearable archives and restore solemn leather-bound chancery chests."],
        betrayal: ["My dapper clerks are dismayed as I outlaw stovepipe filing forever!"]
      ),
    ],
    "thunder-import-duty": [
      .radical: ResponseTiers(
        trueBeliever: ["Tax thunder? Abolish border customs and let every storm rumble free!"],
        pivot: ["Fine polluting factories instead of billing clouds for loud weather!"],
        betrayal: ["My customs inspectors are livid as I waive every thunderclap tariff!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["A smart acoustic border tariff funds lightning rods and weather spires!"],
        pivot: ["Measure loud cross-border squalls fairly and exempt gentle summer rain."],
        betrayal: ["I laughed at sky tariffs, yet now I am weighing foreign thunderclaps!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: [
          "Log major foreign gales at port without billing ordinary afternoon rumbles."
        ],
        pivot: ["Charge a tiny barometer fee only when storms rattle civic windows."],
        betrayal: ["My zealots want fire, and I wrote a gentle window-rattle exemption!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Foreign storms must pay their way! Protect domestic weather at the port!"],
        pivot: ["Keep the brass barometer calibrated so every loud squall pays duty."],
        betrayal: ["I mocked storm duties all week, yet tonight I am taxing foreign thunder!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Turn foreign thunder back at the border with coastal cannon volleys!"],
        pivot: ["Levy punitive tariffs on alien squalls and honor only native clouds."],
        betrayal: ["My peaceful voters are shocked as I fire cannons at foreign thunder!"]
      ),
    ],
    "rainbow-right-of-way": [
      .radical: ResponseTiers(
        trueBeliever: ["Keep tycoon billboards off the sky! Rainbows belong to every worker!"],
        pivot: ["Ban soap slogans from harbor arches and fund street muralists instead!"],
        betrayal: ["My ad-agency backers are choking as I ban every rainbow billboard!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["Auction one tasteful violet arch to fund free ferry passes all summer!"],
        pivot: ["Reserve rainbow edges for civic notices and keep bright ads modest."],
        betrayal: ["I swore skies were sacred, yet now I am auctioning violet arches!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Allow tiny harbor-schedule signs at rainbow bases and leave arches clear."],
        pivot: ["Trial one municipal notice per rainbow while banning loud tonic ads."],
        betrayal: ["My base demanded a crusade, and I zoned the base of the rainbow!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Auction every sky arch to the highest bidder and slash harbor debt!"],
        pivot: ["Enterprise belongs wherever sunlight bends, with neat brass rate cards."],
        betrayal: ["I defended pure skies yesterday, yet tonight I am selling sky ads!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Mercantile slogans defile the heavens! Fly only imperial banners there!"],
        pivot: ["Outlaw sky peddlers and reserve atmospheric arches for state crests."],
        betrayal: ["My merchants are howling as I ban ads and hang state crests on rainbows!"]
      ),
    ],
    "fog-bottling-monopoly": [
      .radical: ResponseTiers(
        trueBeliever: ["Shatter the customs monopoly! Let harbor folk bottle midnight mist free!"],
        pivot: ["Turn fog bottling into a dockside cooperative instead of a state tax!"],
        betrayal: ["My customs chiefs are fainting as I smash their bottled-fog monopoly!"]
      ),
      .liberal: ResponseTiers(
        trueBeliever: ["A clean municipal fog seal guarantees pure harbor mist and funds lamps!"],
        pivot: ["License honest small bottlers under one tidy quality stamp at the pier."],
        betrayal: ["I cheered free-market mist, yet now I am stamping official fog corks!"]
      ),
      .moderate: ResponseTiers(
        trueBeliever: ["Let customs bottle grand export mist and leave personal jars untaxed."],
        pivot: ["Require cork stamps only on crates shipped beyond the harbor wall."],
        betrayal: ["My extremists want war, and I exempted personal midnight fog jars!"]
      ),
      .conservative: ResponseTiers(
        trueBeliever: ["Protect the customs monopoly! Smuggled mist cheats the port treasury!"],
        pivot: ["Patrol the wharves at midnight so every corked fog bottle pays excise."],
        betrayal: ["I bought bootleg mist all week, yet tonight I am raiding fog smugglers!"]
      ),
      .reactionary: ResponseTiers(
        trueBeliever: ["Midnight fog is crown atmosphere! Arrest every unlicensed mist peddler!"],
        pivot: ["Seal the harbor in heavy customs chains and ration fog to noble salons."],
        betrayal: ["My parlor crowd is gasping as I arrest every midnight mist peddler!"]
      ),
    ],
  ]
}
