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
      headline: "Candidate, should we back the national currency with salted butter?",
      detail: "Economists split over whether churns can back the treasury."
    ),
    DebatePrompt(
      id: "mustard-tariff",
      category: .monetarySurrealism,
      headline: "Will you slap an emergency tariff on imported handlebar mustaches?",
      detail: "Domestic waxers warn of a surrealist surplus at the docks."
    ),
    DebatePrompt(
      id: "calendar-reform",
      category: .monetarySurrealism,
      headline: "Should we add a thirteenth month just to balance the city ledger?",
      detail: "Adding an extra Thursday in November to balance the municipal ledger."
    ),
    DebatePrompt(
      id: "banknote-perfume",
      category: .monetarySurrealism,
      headline: "Will you mandate lavender perfume on every freshly printed banknote?",
      detail: "Central bankers insist aromatic bills deter counterfeit laundries."
    ),
    DebatePrompt(
      id: "debt-balloon-bond",
      category: .monetarySurrealism,
      headline: "Should municipal debt float on zeppelins so creditors climb ladders?",
      detail: "Creditors must climb rope ladders to collect quarterly interest."
    ),
    DebatePrompt(
      id: "triangular-coins",
      category: .monetarySurrealism,
      headline: "Will you mint razor-sharp triangular coins to punish clumsy pockets?",
      detail: "Tailors warn sharp change shreds waistcoats faster than inflation."
    ),

    // MARK: - Impossible Transit
    DebatePrompt(
      id: "clockwork-tram",
      category: .impossibleTransit,
      headline: "Should striking clockwork tram conductors get Tuesdays off for soul repair?",
      detail: "Automaton conductors demand Tuesdays off for existential maintenance."
    ),
    DebatePrompt(
      id: "zeppelins-over-opera",
      category: .impossibleTransit,
      headline: "Will you let midnight zeppelins moor straight to the opera spire?",
      detail: "Should dirigibles moor to the municipal opera spire after curfew?"
    ),
    DebatePrompt(
      id: "umbrella-licensing",
      category: .impossibleTransit,
      headline: "Should pedestrians pass a brass umbrella turn-signal exam to walk?",
      detail: "Pedestrians must indicate left turns with brass ferrule taps."
    ),
    DebatePrompt(
      id: "pneumatic-commuter",
      category: .impossibleTransit,
      headline: "Will you fire suburban commuters downtown through velvet brass tubes?",
      detail: "Velvet-lined capsules promise three-minute arrivals and mild vertigo."
    ),
    DebatePrompt(
      id: "escalator-ferry",
      category: .impossibleTransit,
      headline: "Should we replace harbor ferries with an endless oak escalator?",
      detail: "Engineers propose an endless oak escalator spanning the foggy narrows."
    ),
    DebatePrompt(
      id: "velvet-trampoline-boulevard",
      category: .impossibleTransit,
      headline: "Will you pave Grand Boulevard in velvet trampolines for brisk commuting?",
      detail: "Commuters bounce to work while hatmakers report record wind damage."
    ),

    // MARK: - Public Spectacle
    DebatePrompt(
      id: "gaslamp-curfew",
      category: .publicSpectacle,
      headline: "Will you dim the boulevard gaslamps for poets, or floodlight the merchants?",
      detail: "Poets petition for twilight; merchants demand full wattage."
    ),
    DebatePrompt(
      id: "monocle-subsidy",
      category: .publicSpectacle,
      headline: "Should taxpayers fund a free brass monocle for every squinting voter?",
      detail: "Critics argue one-eyed clarity leaves half the electorate squinting."
    ),
    DebatePrompt(
      id: "dream-zoning",
      category: .publicSpectacle,
      headline: "Will you confine all daytime surrealist reveries to the harbor ward?",
      detail: "Industrialists want surrealist reveries confined to the harbor ward."
    ),
    DebatePrompt(
      id: "orchestra-foghorns",
      category: .publicSpectacle,
      headline: "Should cargo foghorns tune to C minor so the harbor weeps in harmony?",
      detail: "Conservatory directors demand shipping lanes harmonize at dusk."
    ),
    DebatePrompt(
      id: "statue-rotation",
      category: .publicSpectacle,
      headline: "Will you spin every bronze civic statue by lottery each Tuesday?",
      detail: "Bronze dignitaries would face a new avenue every Tuesday morning."
    ),
    DebatePrompt(
      id: "kazoo-sneeze-fanfare",
      category: .publicSpectacle,
      headline: "Should theatergoers blow a warning kazoo fanfare before every sneeze?",
      detail: "Etiquette guilds insist brass warning trills protect theater acoustics."
    ),

    // MARK: - Parlor Bureaucracy
    DebatePrompt(
      id: "telegraph-censorship",
      category: .parlorBureaucracy,
      headline: "Will you tax dramatic adverbs wired across the provincial telegraph?",
      detail: "Regulators propose taxing adverbs sent across provincial wires."
    ),
    DebatePrompt(
      id: "phantom-census",
      category: .parlorBureaucracy,
      headline: "Should mirrors count as extra citizens in the parlor district census?",
      detail: "Reflected citizens threaten to double representation in parlor districts."
    ),
    DebatePrompt(
      id: "espresso-ration",
      category: .parlorBureaucracy,
      headline: "Will you ration parliamentary espresso to curb steam-powered filibusters?",
      detail: "Filibusters now run on steam pressure rather than constitutional law."
    ),
    DebatePrompt(
      id: "phonograph-ballot",
      category: .parlorBureaucracy,
      headline: "Should voters sing their ballots into a brass phonograph horn at noon?",
      detail: "Voters may sing their preferences into the brass horn at noon."
    ),
    DebatePrompt(
      id: "pigeon-post",
      category: .parlorBureaucracy,
      headline: "Will you abolish the Pigeon Ministry or grant birds diplomatic immunity?",
      detail: "Carrier birds insist on diplomatic immunity for rooftop dispatches."
    ),
    DebatePrompt(
      id: "tuba-sigh-tax",
      category: .parlorBureaucracy,
      headline: "Should clerks fine any floor sigh louder than a marching brass tuba?",
      detail: "Clerks carry acoustic horns to bill melodramatic floor speeches."
    ),

    // MARK: - Celestial Customs
    DebatePrompt(
      id: "eclipse-toll",
      category: .celestialCustoms,
      headline: "Will you charge voters a brass toll stamp just to watch the solar eclipse?",
      detail: "Customs officers want smoked-glass stamps sold before totality."
    ),
    DebatePrompt(
      id: "moonlight-excise",
      category: .celestialCustoms,
      headline: "Should the port authority levy an excise duty on imported moonlight?",
      detail: "Rooftop astronomers accuse the port authority of taxing silver beams."
    ),
    DebatePrompt(
      id: "comet-quarantine",
      category: .celestialCustoms,
      headline: "Will you quarantine passing comets for fourteen days against wild waltzes?",
      detail: "Health inspectors fear trailing stardust encourages eccentric waltzes."
    ),
    DebatePrompt(
      id: "cloud-anchorage",
      category: .celestialCustoms,
      headline: "Should lingering harbor clouds pay coastal anchorage fees past noon?",
      detail: "Cumulus formations lingering past noon must file a coastal manifest."
    ),
    DebatePrompt(
      id: "aurora-permit",
      category: .celestialCustoms,
      headline: "Will you require northern auroras to carry a stamped city ribbon?",
      detail: "Northern skies may shimmer only with a countersigned municipal ribbon."
    ),
    DebatePrompt(
      id: "shooting-star-deposit",
      category: .celestialCustoms,
      headline: "Should rooftop wishers pay a refundable brass deposit on falling stars?",
      detail: "Wishing committees demand brass receipts before granting rooftop wishes."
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
    from pool: [DebatePrompt] = all
  ) -> TopicSchedule {
    let availableCategories = TopicCategory.allCases.filter { category in
      pool.contains { $0.category == category }
    }
    var shuffledCategories =
      availableCategories.isEmpty ? TopicCategory.allCases : availableCategories
    shuffledCategories.shuffle(using: &rng)

    let targetTurns = max(
      0, totalStandardTurns ?? (max(0, categoriesCount) * max(0, questionsPerCategory)))
    let perBlockLimit = max(1, questionsPerCategory)
    let distinctBlockTarget = min(max(0, categoriesCount), shuffledCategories.count)
    let preferredCategories =
      distinctBlockTarget > 0
      ? Array(shuffledCategories.prefix(distinctBlockTarget))
      : shuffledCategories

    var usedPromptIDs: Set<String> = []
    var blocks: [TopicBlock] = []
    var remainingTurns = targetTurns

    if !pool.isEmpty, remainingTurns > 0, !preferredCategories.isEmpty {
      var categoryCursor = 0
      while remainingTurns > 0 {
        let category = preferredCategories[categoryCursor % preferredCategories.count]
        categoryCursor += 1

        let countForBlock = min(perBlockLimit, remainingTurns)
        let categoryPool = prompts(for: category, from: pool)
        let unusedInCategory = categoryPool.filter { !usedPromptIDs.contains($0.id) }
        let sourcePool =
          if !unusedInCategory.isEmpty {
            unusedInCategory
          } else if !categoryPool.isEmpty {
            categoryPool
          } else {
            pool
          }
        let drawn = draw(count: countForBlock, using: &rng, from: sourcePool)
        guard !drawn.isEmpty else { break }
        for prompt in drawn {
          usedPromptIDs.insert(prompt.id)
        }
        if let existingIndex = blocks.firstIndex(where: { $0.category == category }),
          categoryCursor > preferredCategories.count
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
      blocks.last?.category ?? shuffledCategories.first ?? .monetarySurrealism

    let sdCategoryPool = prompts(for: suddenDeathCategory, from: pool)
    let unusedSDPool = sdCategoryPool.filter { !usedPromptIDs.contains($0.id) }
    let sdSourcePool =
      if !unusedSDPool.isEmpty {
        unusedSDPool
      } else if !sdCategoryPool.isEmpty {
        sdCategoryPool
      } else {
        pool
      }
    let suddenDeathPrompts = draw(
      count: max(0, suddenDeathTurns),
      using: &rng,
      from: sdSourcePool
    )

    return TopicSchedule(
      blocks: blocks,
      suddenDeathCategory: suddenDeathCategory,
      suddenDeathPrompts: suddenDeathPrompts
    )
  }
}
