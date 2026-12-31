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
  public static let all: [DebatePrompt] = base + expansion

  private static let base: [DebatePrompt] = [
    // MARK: - Taxes & Currency (monetarySurrealism)
    DebatePrompt(
      id: "gold-standard-butter",
      category: .monetarySurrealism,
      headline: "Should we ditch gold and back the treasury with salted butter?",
      detail: "Dairy barons cheer inflation-proof churns while central bankers faint."
    ),
    DebatePrompt(
      id: "mustard-tariff",
      category: .monetarySurrealism,
      headline: "Will you slap a luxury excise tax on imported mustache wax?",
      detail: "Domestic waxers demand protection while dandies threaten tax revolts."
    ),
    DebatePrompt(
      id: "calendar-reform",
      category: .monetarySurrealism,
      headline: "Should parliament add a thirteenth tax month to plug the deficit?",
      detail: "An extra November payday fills the treasury if voters do not riot."
    ),
    DebatePrompt(
      id: "banknote-perfume",
      category: .monetarySurrealism,
      headline: "Will you print lavender banknotes to curb tax-dodging cash?",
      detail: "Treasury agents swear perfumed bills expose hidden parlor mattresses."
    ),
    DebatePrompt(
      id: "debt-balloon-bond",
      category: .monetarySurrealism,
      headline: "Should municipal debt float on zeppelins out of creditors' reach?",
      detail: "Bondholders must climb rope ladders just to collect quarterly interest."
    ),
    DebatePrompt(
      id: "triangular-coins",
      category: .monetarySurrealism,
      headline: "Will you mint razor-edged triangular coins to punish hoarding?",
      detail: "Treasury hawks claim pocket-shredding change forces brisk spending."
    ),
    DebatePrompt(
      id: "accordion-interest-rates",
      category: .monetarySurrealism,
      headline: "Should central bank rates expand and shrink by brass accordion?",
      detail: "Bankers want credit squeezed to a waltz while borrowers gasp for air."
    ),
    DebatePrompt(
      id: "velvet-tax-receipts",
      category: .monetarySurrealism,
      headline: "Will you print tax receipts on edible licorice to simplify audits?",
      detail: "Tycoons keep eating their deductions before inspectors reach the desk."
    ),
    DebatePrompt(
      id: "monogrammed-nickel",
      category: .monetarySurrealism,
      headline: "Should every nickel carry a winking mayor to discourage thrift?",
      detail: "Mint bosses claim blinking coins shame misers into spending more."
    ),

    // MARK: - Labor & Infrastructure (impossibleTransit)
    DebatePrompt(
      id: "clockwork-tram",
      category: .impossibleTransit,
      headline: "Should clockwork tram conductors win Tuesdays off at full wages?",
      detail: "Automaton unions threaten a rail strike over existential maintenance."
    ),
    DebatePrompt(
      id: "zeppelins-over-opera",
      category: .impossibleTransit,
      headline: "Will you let private cargo zeppelins dock on the opera spire?",
      detail: "Shipping magnates want midnight freight lanes right over public seats."
    ),
    DebatePrompt(
      id: "umbrella-licensing",
      category: .impossibleTransit,
      headline: "Should commuters pass a brass umbrella turn-signal license exam?",
      detail: "Sidewalk congestion sparks a row over transit rules vs free passage."
    ),
    DebatePrompt(
      id: "pneumatic-commuter",
      category: .impossibleTransit,
      headline: "Will you replace public buses with high-speed pneumatic tubes?",
      detail: "Velvet commuter capsules promise three-minute shifts and mild vertigo."
    ),
    DebatePrompt(
      id: "escalator-ferry",
      category: .impossibleTransit,
      headline: "Should a city-owned oak escalator replace private harbor ferries?",
      detail: "Dock unions back the endless steps while ferry owners cry socialism."
    ),
    DebatePrompt(
      id: "velvet-trampoline-boulevard",
      category: .impossibleTransit,
      headline: "Will you pave Grand Boulevard in springs to cut commute hours?",
      detail: "Workers bounce to factories faster while hatmakers bill the city."
    ),
    DebatePrompt(
      id: "swan-boat-subway",
      category: .impossibleTransit,
      headline: "Should flooded subway tunnels hire unionized swan-boat paddlers?",
      detail: "Transit chiefs promise scenic public jobs and only slightly damp spats."
    ),
    DebatePrompt(
      id: "stilt-express-lane",
      category: .impossibleTransit,
      headline: "Will you carve an express avenue lane for guild workers on stilts?",
      detail: "Stilt unions argue elevated strides beat millionaire motorcades."
    ),
    DebatePrompt(
      id: "accordion-drawbridge",
      category: .impossibleTransit,
      headline: "Should the harbor bridge fold like a concertina for cargo barges?",
      detail: "Public engineers vow musical crossings while commuters fume in line."
    ),

    // MARK: - Speech & Culture (publicSpectacle)
    DebatePrompt(
      id: "gaslamp-curfew",
      category: .publicSpectacle,
      headline: "Will you dim street gaslamps for poets or keep full glare?",
      detail: "Bohemian salons petition for twilight while merchants demand bright signs."
    ),
    DebatePrompt(
      id: "monocle-subsidy",
      category: .publicSpectacle,
      headline: "Should taxpayers fund a free brass monocle for every citizen?",
      detail: "Critics warn one-eyed civic subsidies leave half the public squinting."
    ),
    DebatePrompt(
      id: "dream-zoning",
      category: .publicSpectacle,
      headline: "Will you confine avant-garde daydreaming to the harbor ward?",
      detail: "Censors want surrealist reveries zoned out of respectable boulevards."
    ),
    DebatePrompt(
      id: "orchestra-foghorns",
      category: .publicSpectacle,
      headline: "Should port foghorns tune to C minor under a cultural mandate?",
      detail: "Conservatory chiefs demand artistic shipping lanes at public expense."
    ),
    DebatePrompt(
      id: "statue-rotation",
      category: .publicSpectacle,
      headline: "Will you spin civic bronze statues by weekly public lottery?",
      detail: "Heritage leagues gasp as monuments face a new ward every Tuesday."
    ),
    DebatePrompt(
      id: "kazoo-sneeze-fanfare",
      category: .publicSpectacle,
      headline: "Should theater bylaws require a kazoo warning before sneezing?",
      detail: "Decorum censors insist brass trills defend refined opera culture."
    ),
    DebatePrompt(
      id: "confetti-street-sweeping",
      category: .publicSpectacle,
      headline: "Will you fund brass confetti cannons for every civic parade?",
      detail: "Festival boards cheer public spectacle while taxpayers sweep the curb."
    ),
    DebatePrompt(
      id: "echo-licensing",
      category: .publicSpectacle,
      headline: "Should city censors license every loud plaza speech and echo?",
      detail: "Acoustic wardens want unpaid soapbox reverberations capped at two."
    ),
    DebatePrompt(
      id: "megaphone-quiet-hour",
      category: .publicSpectacle,
      headline: "Will you enforce civic quiet hours by brass megaphone chorus?",
      detail: "Cultural heralds plan to shout state lullabies from every clocktower."
    ),

    // MARK: - Power & Courts (parlorBureaucracy)
    DebatePrompt(
      id: "telegraph-censorship",
      category: .parlorBureaucracy,
      headline: "Will you let courts tax dramatic adverbs wired by telegraph?",
      detail: "Magistrates want seditious modifiers billed across provincial wires."
    ),
    DebatePrompt(
      id: "phantom-census",
      category: .parlorBureaucracy,
      headline: "Should parlor mirrors count as extra voters in gerrymandered wards?",
      detail: "Reflected aristocrats threaten to double wealthy districts' seats."
    ),
    DebatePrompt(
      id: "espresso-ration",
      category: .parlorBureaucracy,
      headline: "Will you ration senate espresso to break marathon filibusters?",
      detail: "Floor obstruction now runs on steam pressure instead of law."
    ),
    DebatePrompt(
      id: "phonograph-ballot",
      category: .parlorBureaucracy,
      headline: "Should voters sing their ballots into a public brass phonograph?",
      detail: "Ballot reformers clash with privacy hawks over vocal voting horns."
    ),
    DebatePrompt(
      id: "pigeon-post",
      category: .parlorBureaucracy,
      headline: "Will you abolish the Pigeon Ministry or grant birds immunity?",
      detail: "Carrier birds claim executive privilege over rooftop state cables."
    ),
    DebatePrompt(
      id: "tuba-sigh-tax",
      category: .parlorBureaucracy,
      headline: "Should parliamentary clerks fine floor sighs louder than a tuba?",
      detail: "Chamber whips carry acoustic horns to silence opposition speeches."
    ),
    DebatePrompt(
      id: "wax-seal-weight-limit",
      category: .parlorBureaucracy,
      headline: "Should courts cap ministerial wax seals to curb red-tape bloat?",
      detail: "Couriers nurse sprained wrists under brick-sized judicial stamps."
    ),
    DebatePrompt(
      id: "teacup-quorum",
      category: .parlorBureaucracy,
      headline: "Will you let empty teacups count toward legislative quorum?",
      detail: "Party whips insist warm saucers prove absent deputies still voted."
    ),
    DebatePrompt(
      id: "stovepipe-filing-cabinet",
      category: .parlorBureaucracy,
      headline: "Should bureaucrats hide public charters inside tall stovepipe hats?",
      detail: "Watchdogs demand open archives instead of wearable state secrets."
    ),

    // MARK: - Borders & Empire (celestialCustoms)
    DebatePrompt(
      id: "eclipse-toll",
      category: .celestialCustoms,
      headline: "Will you charge a border customs stamp to watch the eclipse?",
      detail: "Port wardens want smoked-glass duties collected before totality."
    ),
    DebatePrompt(
      id: "moonlight-excise",
      category: .celestialCustoms,
      headline: "Should harbor customs levy a tariff on imported foreign moonlight?",
      detail: "Protectionists want silver beams taxed like rival clockwork cargo."
    ),
    DebatePrompt(
      id: "comet-quarantine",
      category: .celestialCustoms,
      headline: "Will you quarantine passing comets fourteen days at the border?",
      detail: "Customs hawks fear foreign stardust spreads unpatriotic waltzes."
    ),
    DebatePrompt(
      id: "cloud-anchorage",
      category: .celestialCustoms,
      headline: "Should foreign harbor clouds pay coastal anchorage tariffs?",
      detail: "Border guards insist drifting cumulus must file a port manifest."
    ),
    DebatePrompt(
      id: "aurora-permit",
      category: .celestialCustoms,
      headline: "Will northern auroras need a stamped customs entry ribbon?",
      detail: "Sovereignty hawks demand foreign skies clear passport inspection."
    ),
    DebatePrompt(
      id: "shooting-star-deposit",
      category: .celestialCustoms,
      headline: "Should citizens post a customs bond before wishing on meteors?",
      detail: "Imperial auditors claim cross-border wishes dodge harbor duties."
    ),
    DebatePrompt(
      id: "thunder-import-duty",
      category: .celestialCustoms,
      headline: "Should foreign thunderclaps pay a steep acoustic border tariff?",
      detail: "Customs officers want imported storms weighed by brass barometer."
    ),
    DebatePrompt(
      id: "rainbow-right-of-way",
      category: .celestialCustoms,
      headline: "Will you auction imperial charter flags across harbor rainbows?",
      detail: "Trade syndicates bid for violet arches while neutral ships protest."
    ),
    DebatePrompt(
      id: "fog-bottling-monopoly",
      category: .celestialCustoms,
      headline: "Should the customs house monopolize exported midnight fog?",
      detail: "Harbor smugglers already ship untaxed mist to rival capitals."
    ),

    // MARK: - Land & Industry
    DebatePrompt(
      id: "coal-smog-tax",
      category: .landAndIndustry,
      headline: "Will you bill iron foundries for every black cloud over the docks?",
      detail: "Smokestack soot ruins tenement washdays while mill shares hit highs."
    ),
    DebatePrompt(
      id: "royal-park-copper",
      category: .landAndIndustry,
      headline: "Should copper prospectors tunnel beneath the Grand Elm Promenade?",
      detail: "Mining trusts dangle treasury gold to sink shafts under picnic lawns."
    ),
    DebatePrompt(
      id: "child-hat-press",
      category: .landAndIndustry,
      headline: "Will you raid felt-hat mills running midnight shifts for youths?",
      detail: "Haberdashery bosses warn age bans will double the price of derbies."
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
      headline: "Will you replace glowing elixir peddlers with free ward clinics?",
      detail: "Patients buy radium syrup because private infirmaries charge a fortune."
    ),
    DebatePrompt(
      id: "apprentice-debt-wipe",
      category: .healthAndWelfare,
      headline: "Should parliament wipe out predatory guild-school loan ledgers?",
      detail: "Young draftsmen spend a decade paying compound interest to lenders."
    ),
    DebatePrompt(
      id: "estate-tax-pensions",
      category: .healthAndWelfare,
      headline: "Will you tax mansion heirlooms to guarantee dockworker pensions?",
      detail: "Retired stevedores face poorhouses while grand estates pass untaxed."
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
    rules: RuleSet,
    using rng: inout some RandomNumberGenerator,
    from pool: [DebatePrompt] = all,
    excludedPromptIds: Set<String> = [],
    preferredCategories: [TopicCategory] = [],
    priorCategories: Set<TopicCategory> = []
  ) -> TopicSchedule {
    drawSchedule(
      categoriesCount: rules.categoriesPerMatch,
      questionsPerCategory: rules.questionsPerCategory,
      totalStandardTurns: rules.standardTurns,
      suddenDeathTurns: rules.maxSuddenDeathTurns,
      using: &rng,
      from: pool,
      excludedPromptIds: excludedPromptIds,
      preferredCategories: preferredCategories,
      priorCategories: priorCategories,
      allowedCategories: TopicCategory.categories(forRulesVersion: rules.version)
    )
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
    priorCategories: Set<TopicCategory> = [],
    allowedCategories: [TopicCategory]? = nil
  ) -> TopicSchedule {
    let permittedCategories = allowedCategories ?? TopicCategory.allCases
    let availableCategories = permittedCategories.filter { category in
      pool.contains { $0.category == category }
    }
    let categoryPool = availableCategories.isEmpty ? permittedCategories : availableCategories
    let availableSet = Set(categoryPool)

    var orderedCategories: [TopicCategory] = []
    var seenCategories: Set<TopicCategory> = []

    for preferred in preferredCategories where availableSet.contains(preferred) {
      if seenCategories.insert(preferred).inserted {
        orderedCategories.append(preferred)
      }
    }

    var remainingCandidates = categoryPool.filter { !seenCategories.contains($0) }
    remainingCandidates.shuffle(using: &rng)
    var tieBreakRank: [TopicCategory: Int] = [:]
    for (index, category) in remainingCandidates.enumerated() {
      tieBreakRank[category] = index
    }
    let targetTurns = max(
      0, totalStandardTurns ?? (max(0, categoriesCount) * max(0, questionsPerCategory)))
    let perBlockLimit = max(1, questionsPerCategory)
    var unseenCounts: [TopicCategory: Int] = [:]
    for category in remainingCandidates {
      unseenCounts[category] = pool.count {
        $0.category == category && !excludedPromptIds.contains($0.id)
      }
    }
    remainingCandidates.sort { lhs, rhs in
      let lhsUnseen = unseenCounts[lhs] ?? 0
      let rhsUnseen = unseenCounts[rhs] ?? 0
      let lhsHasFullBlock = lhsUnseen >= perBlockLimit
      let rhsHasFullBlock = rhsUnseen >= perBlockLimit
      if lhsHasFullBlock != rhsHasFullBlock {
        return lhsHasFullBlock
      }
      let lhsSatOut = !priorCategories.contains(lhs)
      let rhsSatOut = !priorCategories.contains(rhs)
      if lhsSatOut != rhsSatOut {
        return lhsSatOut
      }
      if lhsUnseen != rhsUnseen {
        return lhsUnseen > rhsUnseen
      }
      return (tieBreakRank[lhs] ?? 0) < (tieBreakRank[rhs] ?? 0)
    }
    orderedCategories.append(contentsOf: remainingCandidates)

    let distinctBlockTarget = min(max(0, categoriesCount), orderedCategories.count)
    var selectedCategories =
      distinctBlockTarget > 0
      ? Array(orderedCategories.prefix(distinctBlockTarget))
      : orderedCategories
    if preferredCategories.isEmpty && (!priorCategories.isEmpty || !excludedPromptIds.isEmpty) {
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

    // Pick the scheduled block with the highest remaining unseen prompts for sudden death,
    // breaking ties toward the final block so sudden death naturally stays on the closing category
    // while guaranteeing zero repeats across a full Best-of-3 series.
    let suddenDeathCategory: TopicCategory =
      if let bestBlock = blocks.reversed().max(by: { lhs, rhs in
        let lhsUnseen = pool.count {
          $0.category == lhs.category
            && !usedPromptIDs.contains($0.id)
            && !excludedPromptIds.contains($0.id)
        }
        let rhsUnseen = pool.count {
          $0.category == rhs.category
            && !usedPromptIDs.contains($0.id)
            && !excludedPromptIds.contains($0.id)
        }
        return lhsUnseen < rhsUnseen
      }) {
        bestBlock.category
      } else {
        selectedCategories.first ?? .monetarySurrealism
      }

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
