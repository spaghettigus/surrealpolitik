public struct DebatePrompt: Codable, Hashable, Sendable, Identifiable {
  public let id: String
  public let category: TopicCategory
  public let headline: String
  public let detail: String

  public init(
    id: String,
    category: TopicCategory = .monetarySurrealism,
    headline: String,
    detail: String
  ) {
    self.id = id
    self.category = category
    self.headline = headline
    self.detail = detail
  }
}

public enum DebatePrompts {
  public static let all: [DebatePrompt] = [
    // MARK: - Monetary Surrealism
    DebatePrompt(
      id: "gold-standard-butter",
      category: .monetarySurrealism,
      headline: "Should we back our currency with salted butter?",
      detail: "Economists split over whether churns can back the treasury."
    ),
    DebatePrompt(
      id: "mustard-tariff",
      category: .monetarySurrealism,
      headline: "Will you slap a steep tariff on imported mustaches?",
      detail: "Domestic waxers warn of a surrealist surplus at the docks."
    ),
    DebatePrompt(
      id: "calendar-reform",
      category: .monetarySurrealism,
      headline: "Should we add a thirteenth month to balance the ledger?",
      detail: "Adding an extra Thursday in November to balance the municipal ledger."
    ),
    DebatePrompt(
      id: "banknote-perfume",
      category: .monetarySurrealism,
      headline: "Will you scent every fresh banknote with lavender?",
      detail: "Central bankers insist aromatic bills deter counterfeit laundries."
    ),
    DebatePrompt(
      id: "debt-balloon-bond",
      category: .monetarySurrealism,
      headline: "Should city debt float on zeppelins above creditors?",
      detail: "Creditors must climb rope ladders to collect quarterly interest."
    ),
    DebatePrompt(
      id: "triangular-coins",
      category: .monetarySurrealism,
      headline: "Will you mint sharp triangular coins for clumsy pockets?",
      detail: "Tailors warn sharp change shreds waistcoats faster than inflation."
    ),
    DebatePrompt(
      id: "accordion-interest-rates",
      category: .monetarySurrealism,
      headline: "Should central bank rates expand and shrink by brass accordion?",
      detail: "Treasury soloists want monetary policy squeezed to a brisk waltz."
    ),
    DebatePrompt(
      id: "velvet-tax-receipts",
      category: .monetarySurrealism,
      headline: "Will you print tax receipts on edible licorice parchment?",
      detail: "Auditors complain taxpayers keep chewing through their deductions."
    ),
    DebatePrompt(
      id: "monogrammed-nickel",
      category: .monetarySurrealism,
      headline: "Should every nickel carry the mayor's winking portrait?",
      detail: "Mint engravers claim blinking coins deter frugal hoarding."
    ),

    // MARK: - Impossible Transit
    DebatePrompt(
      id: "clockwork-tram",
      category: .impossibleTransit,
      headline: "Should clockwork tram conductors get Tuesdays for soul repair?",
      detail: "Automaton conductors demand Tuesdays off for existential maintenance."
    ),
    DebatePrompt(
      id: "zeppelins-over-opera",
      category: .impossibleTransit,
      headline: "Will you let midnight zeppelins moor to the opera spire?",
      detail: "Should dirigibles moor to the municipal opera spire after curfew?"
    ),
    DebatePrompt(
      id: "umbrella-licensing",
      category: .impossibleTransit,
      headline: "Should walkers pass a brass umbrella turn-signal exam?",
      detail: "Pedestrians must indicate left turns with brass ferrule taps."
    ),
    DebatePrompt(
      id: "pneumatic-commuter",
      category: .impossibleTransit,
      headline: "Will you fire commuters downtown in velvet brass tubes?",
      detail: "Velvet-lined capsules promise three-minute arrivals and mild vertigo."
    ),
    DebatePrompt(
      id: "escalator-ferry",
      category: .impossibleTransit,
      headline: "Should an endless oak escalator replace harbor ferries?",
      detail: "Engineers propose an endless oak escalator spanning the foggy narrows."
    ),
    DebatePrompt(
      id: "velvet-trampoline-boulevard",
      category: .impossibleTransit,
      headline: "Will you pave Grand Boulevard in velvet trampolines?",
      detail: "Commuters bounce to work while hatmakers report record wind damage."
    ),
    DebatePrompt(
      id: "swan-boat-subway",
      category: .impossibleTransit,
      headline: "Should flooded subway tunnels run pedal-powered brass swans?",
      detail: "Transit commissioners promise scenic commutes and damp spats."
    ),
    DebatePrompt(
      id: "stilt-express-lane",
      category: .impossibleTransit,
      headline: "Will you reserve the center lane for commuters on oak stilts?",
      detail: "Stilt guilds argue elevated strides cut rush-hour bottlenecks."
    ),
    DebatePrompt(
      id: "accordion-drawbridge",
      category: .impossibleTransit,
      headline: "Should the harbor bridge fold like a concertina for tugboats?",
      detail: "Engineers vow musical crossings whenever tall barges pass."
    ),

    // MARK: - Public Spectacle
    DebatePrompt(
      id: "gaslamp-curfew",
      category: .publicSpectacle,
      headline: "Will you dim the gaslamps for poets or keep full glare?",
      detail: "Poets petition for twilight; merchants demand full wattage."
    ),
    DebatePrompt(
      id: "monocle-subsidy",
      category: .publicSpectacle,
      headline: "Should taxpayers fund a free brass monocle per voter?",
      detail: "Critics argue one-eyed clarity leaves half the electorate squinting."
    ),
    DebatePrompt(
      id: "dream-zoning",
      category: .publicSpectacle,
      headline: "Will you confine all daydreams to the harbor ward?",
      detail: "Industrialists want surrealist reveries confined to the harbor ward."
    ),
    DebatePrompt(
      id: "orchestra-foghorns",
      category: .publicSpectacle,
      headline: "Should cargo foghorns tune to C minor at dusk?",
      detail: "Conservatory directors demand shipping lanes harmonize at dusk."
    ),
    DebatePrompt(
      id: "statue-rotation",
      category: .publicSpectacle,
      headline: "Will you spin civic bronze statues by Tuesday lottery?",
      detail: "Bronze dignitaries would face a new avenue every Tuesday morning."
    ),
    DebatePrompt(
      id: "kazoo-sneeze-fanfare",
      category: .publicSpectacle,
      headline: "Should theatergoers blow a kazoo fanfare before sneezing?",
      detail: "Etiquette guilds insist brass warning trills protect theater acoustics."
    ),
    DebatePrompt(
      id: "confetti-street-sweeping",
      category: .publicSpectacle,
      headline: "Will you replace rain gutters with brass confetti cannons?",
      detail: "Festival boards insist wet parades deserve dry ticker tape."
    ),
    DebatePrompt(
      id: "echo-licensing",
      category: .publicSpectacle,
      headline: "Should grand plazas license every dramatic opera echo?",
      detail: "Acoustic wardens want unpaid reverberations capped at two."
    ),
    DebatePrompt(
      id: "megaphone-quiet-hour",
      category: .publicSpectacle,
      headline: "Will you enforce afternoon naps by brass megaphone chorus?",
      detail: "Civic heralds plan to shout lullabies from every clocktower."
    ),

    // MARK: - Parlor Bureaucracy
    DebatePrompt(
      id: "telegraph-censorship",
      category: .parlorBureaucracy,
      headline: "Will you tax dramatic adverbs wired by telegraph?",
      detail: "Regulators propose taxing adverbs sent across provincial wires."
    ),
    DebatePrompt(
      id: "phantom-census",
      category: .parlorBureaucracy,
      headline: "Should parlor mirrors count as extra citizens in the census?",
      detail: "Reflected citizens threaten to double representation in parlor districts."
    ),
    DebatePrompt(
      id: "espresso-ration",
      category: .parlorBureaucracy,
      headline: "Will you ration chamber espresso to slow filibusters?",
      detail: "Filibusters now run on steam pressure rather than constitutional law."
    ),
    DebatePrompt(
      id: "phonograph-ballot",
      category: .parlorBureaucracy,
      headline: "Should voters sing ballots into a brass phonograph at noon?",
      detail: "Voters may sing their preferences into the brass horn at noon."
    ),
    DebatePrompt(
      id: "pigeon-post",
      category: .parlorBureaucracy,
      headline: "Will you abolish the Pigeon Ministry or grant immunity?",
      detail: "Carrier birds insist on diplomatic immunity for rooftop dispatches."
    ),
    DebatePrompt(
      id: "tuba-sigh-tax",
      category: .parlorBureaucracy,
      headline: "Should clerks fine floor sighs louder than a brass tuba?",
      detail: "Clerks carry acoustic horns to bill melodramatic floor speeches."
    ),
    DebatePrompt(
      id: "wax-seal-weight-limit",
      category: .parlorBureaucracy,
      headline: "Should ministerial wax seals weigh no more than a teacup?",
      detail: "Couriers report sprained wrists from ceremonial brick-sized seals."
    ),
    DebatePrompt(
      id: "teacup-quorum",
      category: .parlorBureaucracy,
      headline: "Will you count empty porcelain teacups toward chamber quorum?",
      detail: "Whips argue warm saucers prove a deputy was just in the room."
    ),
    DebatePrompt(
      id: "stovepipe-filing-cabinet",
      category: .parlorBureaucracy,
      headline: "Should clerks store city charters inside tall stovepipe hats?",
      detail: "Archivists claim wearable ledgers speed up floor amendments."
    ),

    // MARK: - Celestial Customs
    DebatePrompt(
      id: "eclipse-toll",
      category: .celestialCustoms,
      headline: "Will you charge a brass toll stamp to watch the eclipse?",
      detail: "Customs officers want smoked-glass stamps sold before totality."
    ),
    DebatePrompt(
      id: "moonlight-excise",
      category: .celestialCustoms,
      headline: "Should the port levy an excise duty on imported moonlight?",
      detail: "Rooftop astronomers accuse the port authority of taxing silver beams."
    ),
    DebatePrompt(
      id: "comet-quarantine",
      category: .celestialCustoms,
      headline: "Will you quarantine comets fourteen days for wild waltzes?",
      detail: "Health inspectors fear trailing stardust encourages eccentric waltzes."
    ),
    DebatePrompt(
      id: "cloud-anchorage",
      category: .celestialCustoms,
      headline: "Should lingering harbor clouds pay coastal anchorage fees?",
      detail: "Cumulus formations lingering past noon must file a coastal manifest."
    ),
    DebatePrompt(
      id: "aurora-permit",
      category: .celestialCustoms,
      headline: "Will northern auroras need a stamped municipal ribbon?",
      detail: "Northern skies may shimmer only with a countersigned municipal ribbon."
    ),
    DebatePrompt(
      id: "shooting-star-deposit",
      category: .celestialCustoms,
      headline: "Should rooftop wishers pay a deposit on falling stars?",
      detail: "Wishing committees demand brass receipts before granting rooftop wishes."
    ),
    DebatePrompt(
      id: "thunder-import-duty",
      category: .celestialCustoms,
      headline: "Should foreign thunderclaps pay an acoustic border tariff?",
      detail: "Border wardens want rolling storms weighed by brass barometer."
    ),
    DebatePrompt(
      id: "rainbow-right-of-way",
      category: .celestialCustoms,
      headline: "Will you auction municipal billboards across harbor rainbows?",
      detail: "Advertisers bid for violet arches while painters threaten strikes."
    ),
    DebatePrompt(
      id: "fog-bottling-monopoly",
      category: .celestialCustoms,
      headline: "Should the customs house monopolize bottled midnight fog?",
      detail: "Smugglers already peddle unlicensed harbor mist to inland salons."
    ),

    // MARK: - Land & Industry
    DebatePrompt(
      id: "coal-smog-tax",
      category: .landAndIndustry,
      headline: "Will you tax coal barons for choking sepia smog over tenements?",
      detail: "Foundry chimneys turn laundry black while profits soar on the bourse."
    ),
    DebatePrompt(
      id: "royal-park-copper",
      category: .landAndIndustry,
      headline: "Should magnates strip-mine the last royal park for copper ore?",
      detail: "Syndicates bid millions to dig beneath the city's oldest elms."
    ),
    DebatePrompt(
      id: "child-hat-press",
      category: .landAndIndustry,
      headline: "Will you outlaw child shifts inside steam-powered hat presses?",
      detail: "Mill bosses warn banning ten-year-olds will raise derby prices."
    ),
    DebatePrompt(
      id: "river-dye-dump",
      category: .landAndIndustry,
      headline: "Should textile mills pay fines for dyeing the river magenta?",
      detail: "Harbor fish now glow fuchsia while dyehouses claim boom-year growth."
    ),
    DebatePrompt(
      id: "rail-land-grab",
      category: .landAndIndustry,
      headline: "Will you seize private orchards for a gilded express railway?",
      detail: "Rail barons demand eminent domain straight through small farms."
    ),
    DebatePrompt(
      id: "timber-clearcut",
      category: .landAndIndustry,
      headline: "Should lumber syndicates clear-cut the watershed for parlor oak?",
      detail: "Logging chiefs promise cheap parquet while hill towns fear mudslides."
    ),
    DebatePrompt(
      id: "factory-boiler-valve",
      category: .landAndIndustry,
      headline: "Will you mandate surprise safety inspections on factory boilers?",
      detail: "Boiler explosions rattle the wharf while owners call inspectors meddling."
    ),
    DebatePrompt(
      id: "oil-derrick-plaza",
      category: .landAndIndustry,
      headline: "Should wildcatters drill a brass oil derrick in Opera Plaza?",
      detail: "Geologists swear crude lies beneath the fountain and symphony hall."
    ),
    DebatePrompt(
      id: "mineral-monopoly",
      category: .landAndIndustry,
      headline: "Will you break up the steel cartel fixing girders and bridge rivets?",
      detail: "One trust controls every foundry from the dockyard to the spire."
    ),

    // MARK: - Health & Welfare
    DebatePrompt(
      id: "snake-oil-hospitals",
      category: .healthAndWelfare,
      headline: "Will you replace patent-medicine barons with free public clinics?",
      detail: "Workers buy glowing tonics because hospital wards charge a month's pay."
    ),
    DebatePrompt(
      id: "apprentice-debt-wipe",
      category: .healthAndWelfare,
      headline: "Should the city cancel crushing tuition debts for apprentices?",
      detail: "Young machinists spend a decade paying interest to gilded academies."
    ),
    DebatePrompt(
      id: "estate-tax-pensions",
      category: .healthAndWelfare,
      headline: "Will you fund guaranteed old-age pensions via inheritance taxes?",
      detail: "Retired dockers face poorhouses while grand estates pass untaxed."
    ),
    DebatePrompt(
      id: "milk-adulteration",
      category: .healthAndWelfare,
      headline: "Should city chemists jail dairies that water milk with chalk?",
      detail: "Tenement nurseries demand pure milk inspections at every creamery."
    ),
    DebatePrompt(
      id: "orphan-workhouse",
      category: .healthAndWelfare,
      headline: "Will you close harsh workhouses in favor of public family stipends?",
      detail: "Reformers call workhouses cruel while hawks fear idle parlors."
    ),
    DebatePrompt(
      id: "rent-strike-freeze",
      category: .healthAndWelfare,
      headline: "Should parliament cap tenement rents during winter coal shortages?",
      detail: "Landlords double leases as frost creeps up the brick stairwells."
    ),
    DebatePrompt(
      id: "asylum-reform",
      category: .healthAndWelfare,
      headline: "Will you replace locked charity wards with funded neighborhood care?",
      detail: "Doctors beg for modern clinics instead of Dickensian stone halls."
    ),
    DebatePrompt(
      id: "soup-kitchen-voucher",
      category: .healthAndWelfare,
      headline: "Should the treasury fund hot school lunches in every tenement ward?",
      detail: "Teachers report hungry pupils nodding off over arithmetic slates."
    ),
    DebatePrompt(
      id: "factory-injury-fund",
      category: .healthAndWelfare,
      headline: "Will you force employers to pay into a disabled workers' pension?",
      detail: "Injured machinists currently receive a brass pocket watch and a dismissal."
    ),
  ]

  public static func prompts(
    for category: TopicCategory,
    from pool: [DebatePrompt] = all
  ) -> [DebatePrompt] {
    pool.filter { $0.category == category }
  }

  public static func draw(
    count: Int,
    using rng: inout some RandomNumberGenerator,
    from pool: [DebatePrompt] = all
  ) -> [DebatePrompt] {
    guard count > 0, !pool.isEmpty else { return [] }
    var result: [DebatePrompt] = []
    result.reserveCapacity(count)
    while result.count < count {
      var shuffled = pool
      shuffled.shuffle(using: &rng)
      let needed = min(shuffled.count, count - result.count)
      result.append(contentsOf: shuffled.prefix(needed))
    }
    return result
  }

  public static func drawSchedule(
    categoriesCount: Int = 3,
    questionsPerCategory: Int = 3,
    totalStandardTurns: Int? = nil,
    suddenDeathTurns: Int = 3,
    using rng: inout some RandomNumberGenerator,
    from pool: [DebatePrompt] = all,
    excludedPromptIds: Set<String> = [],
    preferredCategories: [TopicCategory] = [],
    priorCategories: Set<TopicCategory> = []
  ) -> TopicSchedule {
    let availableCategories = TopicCategory.allCases.filter { category in
      pool.contains { $0.category == category }
    }
    let categoryPool = availableCategories.isEmpty ? TopicCategory.allCases : availableCategories
    let availableSet = Set(categoryPool)

    var orderedCategories: [TopicCategory] = []
    var seenCategories: Set<TopicCategory> = []

    for preferred in preferredCategories where availableSet.contains(preferred) {
      if seenCategories.insert(preferred).inserted {
        orderedCategories.append(preferred)
      }
    }

    var sittingOut = categoryPool.filter {
      !priorCategories.contains($0) && !seenCategories.contains($0)
    }
    sittingOut.shuffle(using: &rng)
    for category in sittingOut {
      seenCategories.insert(category)
      orderedCategories.append(category)
    }

    var previouslyPlayed = categoryPool.filter { !seenCategories.contains($0) }
    previouslyPlayed.shuffle(using: &rng)
    orderedCategories.append(contentsOf: previouslyPlayed)

    let targetTurns = max(
      0, totalStandardTurns ?? (max(0, categoriesCount) * max(0, questionsPerCategory)))
    let perBlockLimit = max(1, questionsPerCategory)
    let distinctBlockTarget = min(max(0, categoriesCount), orderedCategories.count)
    var selectedCategories =
      distinctBlockTarget > 0
      ? Array(orderedCategories.prefix(distinctBlockTarget))
      : orderedCategories
    if preferredCategories.isEmpty && !priorCategories.isEmpty {
      selectedCategories.shuffle(using: &rng)
    }

    var usedPromptIDs: Set<String> = []
    var blocks: [TopicBlock] = []
    var remainingTurns = targetTurns

    if !pool.isEmpty, remainingTurns > 0, !selectedCategories.isEmpty {
      var categoryCursor = 0
      while remainingTurns > 0 {
        let category = selectedCategories[categoryCursor % selectedCategories.count]
        categoryCursor += 1

        let countForBlock = min(perBlockLimit, remainingTurns)
        let categoryPool = prompts(for: category, from: pool)
        let drawn = drawTiered(
          count: countForBlock,
          categoryPool: categoryPool,
          fullPool: pool,
          usedInMatch: &usedPromptIDs,
          excludedAcrossGames: excludedPromptIds,
          using: &rng
        )
        guard !drawn.isEmpty else { break }
        if let existingIndex = blocks.firstIndex(where: { $0.category == category }),
          categoryCursor > selectedCategories.count
        {
          let combined = blocks[existingIndex].prompts + drawn
          blocks[existingIndex] = TopicBlock(category: category, prompts: combined)
        } else {
          blocks.append(TopicBlock(category: category, prompts: drawn))
        }
        remainingTurns -= drawn.count
      }
    }

    // Sudden death stays on the final scheduled category so players always know and have quizzed on it.
    let suddenDeathCategory =
      blocks.last?.category ?? selectedCategories.first ?? .monetarySurrealism

    let sdCategoryPool = prompts(for: suddenDeathCategory, from: pool)
    let suddenDeathPrompts = drawTiered(
      count: max(0, suddenDeathTurns),
      categoryPool: sdCategoryPool,
      fullPool: pool,
      usedInMatch: &usedPromptIDs,
      excludedAcrossGames: excludedPromptIds,
      using: &rng
    )

    return TopicSchedule(
      blocks: blocks,
      suddenDeathCategory: suddenDeathCategory,
      suddenDeathPrompts: suddenDeathPrompts
    )
  }

  /// Draws `count` prompts prioritizing:
  /// 1. Category prompts unused in this match AND not in `excludedAcrossGames` (unseen across series)
  /// 2. Category prompts unused in this match (seen in an earlier game, avoiding intra-match repeats)
  /// 3. Full category pool, then full prompt pool (only if a custom pool is smaller than `count`).
  private static func drawTiered(
    count: Int,
    categoryPool: [DebatePrompt],
    fullPool: [DebatePrompt],
    usedInMatch: inout Set<String>,
    excludedAcrossGames: Set<String>,
    using rng: inout some RandomNumberGenerator
  ) -> [DebatePrompt] {
    guard count > 0 else { return [] }
    var result: [DebatePrompt] = []
    result.reserveCapacity(count)

    func takeWithoutReplacement(from candidates: [DebatePrompt]) {
      let remaining = count - result.count
      guard remaining > 0, !candidates.isEmpty else { return }
      var shuffled = candidates
      shuffled.shuffle(using: &rng)
      let slice = shuffled.prefix(remaining)
      for prompt in slice {
        result.append(prompt)
        usedInMatch.insert(prompt.id)
      }
    }

    // Tier 1: unseen across series and unused in this match
    let unseen = categoryPool.filter {
      !usedInMatch.contains($0.id) && !excludedAcrossGames.contains($0.id)
    }
    takeWithoutReplacement(from: unseen)

    // Tier 2: unused in this match (may have appeared in a prior game of a long series)
    if result.count < count {
      let unusedInCategory = categoryPool.filter { !usedInMatch.contains($0.id) }
      takeWithoutReplacement(from: unusedInCategory)
    }

    // Tier 3: fallback with replacement only if categoryPool itself has fewer than `count` prompts
    if result.count < count {
      let fallbackSource = categoryPool.isEmpty ? fullPool : categoryPool
      let extra = draw(count: count - result.count, using: &rng, from: fallbackSource)
      for prompt in extra {
        result.append(prompt)
        usedInMatch.insert(prompt.id)
      }
    }

    return result
  }
}
