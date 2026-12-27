public struct AlignmentQuizChoice: Codable, Hashable, Sendable, Identifiable {
  public let id: String
  public let text: String
  public let ideology: Ideology

  public init(id: String, text: String, ideology: Ideology) {
    self.id = id
    self.text = text
    self.ideology = ideology
  }
}

public struct AlignmentQuizQuestion: Codable, Hashable, Sendable, Identifiable {
  public let id: String
  public let category: TopicCategory
  public let prompt: String
  public let choices: [AlignmentQuizChoice]

  public init(
    id: String,
    category: TopicCategory,
    prompt: String,
    choices: [AlignmentQuizChoice]
  ) {
    self.id = id
    self.category = category
    self.prompt = prompt
    self.choices = choices
  }
}

public enum AlignmentQuiz {
  public static let allQuestions: [AlignmentQuizQuestion] = [
    // MARK: - Monetary Surrealism (5 questions)
    AlignmentQuizQuestion(
      id: "ms-1",
      category: .monetarySurrealism,
      prompt:
        "The treasury vaults have overflowed with salted butter. What backs the currency next?",
      choices: [
        AlignmentQuizChoice(
          id: "ms-1-rad", text: "Abolish coinage and trade in collective IOUs.", ideology: .radical),
        AlignmentQuizChoice(
          id: "ms-1-lib", text: "Peg half to butter and half to public arts bonds.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "ms-1-mod", text: "Form a bipartisan dairy auditing commission.", ideology: .moderate),
        AlignmentQuizChoice(
          id: "ms-1-con", text: "Return immediately to heavy silver ingots.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "ms-1-rea", text: "Mint imperial sovereigns stamped with the Duke's crest.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "ms-2",
      category: .monetarySurrealism,
      prompt: "Imported surrealist mustaches are undercutting local wax guilds.",
      choices: [
        AlignmentQuizChoice(
          id: "ms-2-rad", text: "Nationalize the mustache ateliers for the workers.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "ms-2-lib", text: "Subsidize apprentice barbers while keeping ports open.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "ms-2-mod", text: "Set a modest seasonal quota on foreign whiskers.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "ms-2-con", text: "Raise a steep protective tariff at every pier.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "ms-2-rea", text: "Ban all non-hereditary facial hair by royal decree.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "ms-3",
      category: .monetarySurrealism,
      prompt: "To close the deficit, clerks propose inserting a thirteenth month into autumn.",
      choices: [
        AlignmentQuizChoice(
          id: "ms-3-rad", text: "Declare the extra month a rent-free Jubilee.", ideology: .radical),
        AlignmentQuizChoice(
          id: "ms-3-lib", text: "Dedicate it to civic schools and jazz festivals.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "ms-3-mod", text: "Trial a single extra Thursday before committing.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "ms-3-con", text: "Cut parlor expenditures instead of tampering with time.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "ms-3-rea", text: "Restore the Julian calendar and fine dissenters.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "ms-4",
      category: .monetarySurrealism,
      prompt: "Banknotes perfumed with lavender are sparking debates in the bourse.",
      choices: [
        AlignmentQuizChoice(
          id: "ms-4-rad", text: "Burn the perfumed notes and issue labor vouchers.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "ms-4-lib", text: "Let every neighborhood vote on its own bouquet.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "ms-4-mod", text: "Restrict fragrance to denominations above ten crowns.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "ms-4-con", text: "Keep bills unscented and ledger-strict.", ideology: .conservative),
        AlignmentQuizChoice(
          id: "ms-4-rea", text: "Reserve floral ink exclusively for the aristocracy.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "ms-5",
      category: .monetarySurrealism,
      prompt: "Municipal bonds are now tethered to dirigibles hovering above the stock exchange.",
      choices: [
        AlignmentQuizChoice(
          id: "ms-5-rad", text: "Cut the tethers and cancel all municipal debt.", ideology: .radical
        ),
        AlignmentQuizChoice(
          id: "ms-5-lib", text: "Open the gondolas to small-savings cooperatives.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "ms-5-mod", text: "Lower the balloons to roof height for safer audits.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "ms-5-con", text: "Anchor the treasury firmly in granite vaults.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "ms-5-rea", text: "Grant exclusive mooring rights to landed syndicates.",
          ideology: .reactionary),
      ]
    ),

    // MARK: - Impossible Transit (5 questions)
    AlignmentQuizQuestion(
      id: "it-1",
      category: .impossibleTransit,
      prompt: "Clockwork tram conductors demand Tuesdays off for existential maintenance.",
      choices: [
        AlignmentQuizChoice(
          id: "it-1-rad", text: "Grant full automaton self-governance on the rails.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "it-1-lib", text: "Guarantee paid oil-and-reflection Tuesdays.", ideology: .liberal),
        AlignmentQuizChoice(
          id: "it-1-mod", text: "Stagger half-day maintenance shifts across the week.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "it-1-con", text: "Enforce the original brass timetable contracts.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "it-1-rea", text: "Replace the automatons with horse-drawn carriages.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "it-2",
      category: .impossibleTransit,
      prompt: "Dirigibles wish to moor to the municipal opera spire after midnight.",
      choices: [
        AlignmentQuizChoice(
          id: "it-2-rad", text: "Turn the opera house into a free public airship depot.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "it-2-lib", text: "Allow midnight berths if they fund rooftop concerts.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "it-2-mod", text: "Permit quiet moorings on weekends with decibel limits.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "it-2-con", text: "Keep commercial dirigibles confined to the outer docks.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "it-2-rea", text: "Forbid all heavier-than-gossip air traffic over the city.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "it-3",
      category: .impossibleTransit,
      prompt: "Traffic wardens want pedestrians to signal turns with brass umbrella taps.",
      choices: [
        AlignmentQuizChoice(
          id: "it-3-rad", text: "Abolish boulevards and reclaim streets for wandering.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "it-3-lib", text: "Provide free municipal umbrellas at every corner.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "it-3-mod", text: "Require signals only during rush-hour drizzle.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "it-3-con", text: "Rely on traditional polite nods and curb etiquette.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "it-3-rea", text: "Clear the sidewalks whenever a motorcade approaches.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "it-4",
      category: .impossibleTransit,
      prompt: "Pneumatic commuter tubes promise three-minute rides with mild vertigo.",
      choices: [
        AlignmentQuizChoice(
          id: "it-4-rad", text: "Build free public tubes straight into every factory.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "it-4-lib", text: "Fund safety cushions and universal fare passes.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "it-4-mod", text: "Run a single pilot line from the harbor to city hall.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "it-4-con", text: "Let private investors bear the risk of brass plumbing.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "it-4-rea", text: "Ban subterranean tubes as an affront to dignified gait.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "it-5",
      category: .impossibleTransit,
      prompt: "Engineers propose an endless oak escalator spanning the foggy harbor.",
      choices: [
        AlignmentQuizChoice(
          id: "it-5-rad", text: "Dismantle toll bridges and socialize the harbor steps.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "it-5-lib", text: "Approve it with covered benches and union upkeep.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "it-5-mod", text: "Pair a modest escalator with existing steam ferries.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "it-5-con", text: "Reject extravagant woodwork and repair the pier.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "it-5-rea", text: "Preserve the harbor crossing for chartered barges only.",
          ideology: .reactionary),
      ]
    ),

    // MARK: - Public Spectacle (5 questions)
    AlignmentQuizQuestion(
      id: "ps-1",
      category: .publicSpectacle,
      prompt: "Poets petition to dim the boulevard gaslamps while merchants demand full wattage.",
      choices: [
        AlignmentQuizChoice(
          id: "ps-1-rad", text: "Hand the gas valves over to neighborhood assemblies.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "ps-1-lib", text: "Designate alternating twilight avenues for the arts.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "ps-1-mod", text: "Dim lamps by half after ten o'clock.", ideology: .moderate),
        AlignmentQuizChoice(
          id: "ps-1-con", text: "Keep boulevards brightly lit for commerce and order.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "ps-1-rea", text: "Enforce a strict curfew and extinguish lamps at nine.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "ps-2",
      category: .publicSpectacle,
      prompt: "Should the city endow every citizen with a complimentary brass monocle?",
      choices: [
        AlignmentQuizChoice(
          id: "ps-2-rad", text: "Melt gilded monocles into communal telescopes.", ideology: .radical
        ),
        AlignmentQuizChoice(
          id: "ps-2-lib", text: "Yes—universal optical flair elevates civic discourse.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "ps-2-mod", text: "Offer discounted spectacles through local opticians.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "ps-2-con", text: "Citizens should purchase their own haberdashery.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "ps-2-rea", text: "Monocles belong solely to titled magistrates.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "ps-3",
      category: .publicSpectacle,
      prompt: "Industrialists want surrealist daydreams zoned strictly to the harbor ward.",
      choices: [
        AlignmentQuizChoice(
          id: "ps-3-rad", text: "Turn the stock exchange floor into a dream commons.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "ps-3-lib", text: "Protect daydreaming as a fundamental boulevard right.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "ps-3-mod", text: "Mark quiet daydream lanes inside municipal parks.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "ps-3-con", text: "Keep reveries out of busy commercial intersections.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "ps-3-rea", text: "Outlaw unscheduled woolgathering during work hours.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "ps-4",
      category: .publicSpectacle,
      prompt: "Conservatory directors want every harbor foghorn tuned to C minor.",
      choices: [
        AlignmentQuizChoice(
          id: "ps-4-rad", text: "Compose an avant-garde brass symphony for dockworkers.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "ps-4-lib", text: "Fund harmonic retuning as a public acoustic gift.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "ps-4-mod", text: "Tune only passenger ferries and leave freighters loud.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "ps-4-con", text: "Prioritize maritime safety over conservatory taste.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "ps-4-rea", text: "Mandate classical marches approved by the Admiralty.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "ps-5",
      category: .publicSpectacle,
      prompt: "A lottery would rotate every bronze civic statue to face a new street each week.",
      choices: [
        AlignmentQuizChoice(
          id: "ps-5-rad", text: "Replace the pedestals with rotating citizen soapboxes.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "ps-5-lib", text: "Spin them weekly—every ward deserves a bronze wink.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "ps-5-mod", text: "Rotate statues once a season during civic parades.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "ps-5-con", text: "Leave historical monuments bolted as originally sited.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "ps-5-rea", text: "Face all monuments permanently toward the palace.",
          ideology: .reactionary),
      ]
    ),

    // MARK: - Parlor Bureaucracy (5 questions)
    AlignmentQuizQuestion(
      id: "pb-1",
      category: .parlorBureaucracy,
      prompt: "Regulators propose taxing every adverb sent over provincial telegraph wires.",
      choices: [
        AlignmentQuizChoice(
          id: "pb-1-rad", text: "Open the telegraph lines free to every citizen.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "pb-1-lib", text: "Exempt poets, journalists, and love letters.", ideology: .liberal),
        AlignmentQuizChoice(
          id: "pb-1-mod", text: "Charge a flat per-dispatch fee regardless of grammar.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "pb-1-con", text: "Keep private wires free of bureaucratic meddling.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "pb-1-rea", text: "Require state censors to approve every adjective too.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "pb-2",
      category: .parlorBureaucracy,
      prompt: "Reflected citizens in parlor mirrors are demanding inclusion in the census.",
      choices: [
        AlignmentQuizChoice(
          id: "pb-2-rad", text: "Enfranchise reflections—every double has a voice.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "pb-2-lib", text: "Count them for public library funding, not seats.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "pb-2-mod", text: "Appoint a nonpartisan committee of glassmakers.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "pb-2-con", text: "Count only flesh-and-blood taxpayers on the rolls.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "pb-2-rea", text: "Tax ornate mirrors as luxury contraband.", ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "pb-3",
      category: .parlorBureaucracy,
      prompt: "Parliamentary filibusters now run on pressurized espresso machines.",
      choices: [
        AlignmentQuizChoice(
          id: "pb-3-rad", text: "Abolish the upper chamber and brew coffee for all.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "pb-3-lib", text: "Cap speeches at ten minutes and share the espresso.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "pb-3-mod", text: "Limit each caucus to two demitasses per debate.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "pb-3-con", text: "Preserve traditional floor rules and kettle tea.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "pb-3-rea", text: "Suspend debate altogether when the Chancellor speaks.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "pb-4",
      category: .parlorBureaucracy,
      prompt: "Voters may soon sing their ballots into brass phonograph horns at noon.",
      choices: [
        AlignmentQuizChoice(
          id: "pb-4-rad", text: "Hold open-air choral assemblies in every square.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "pb-4-lib", text: "Offer sung, written, and whispered ballot booths.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "pb-4-mod", text: "Accept wax cylinders alongside stamped paper slips.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "pb-4-con", text: "Stick to quiet, verifiable paper ledgers.", ideology: .conservative
        ),
        AlignmentQuizChoice(
          id: "pb-4-rea", text: "Restrict suffrage to accredited baritones of property.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "pb-5",
      category: .parlorBureaucracy,
      prompt:
        "Carrier pigeons at the ministry insist on diplomatic immunity for rooftop dispatches.",
      choices: [
        AlignmentQuizChoice(
          id: "pb-5-rad", text: "Disband the secret pigeon corps and publish all cables.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "pb-5-lib", text: "Grant birds whistleblower protection and grain pensions.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "pb-5-mod", text: "Issue numbered ankle bands with clear flight charters.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "pb-5-con", text: "Audit the dovecote budget and trim idle flocks.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "pb-5-rea", text: "Place the Pigeon Ministry under martial command.",
          ideology: .reactionary),
      ]
    ),

    // MARK: - Celestial Customs (5 questions)
    AlignmentQuizQuestion(
      id: "cc-1",
      category: .celestialCustoms,
      prompt: "Customs officers want to levy a smoked-glass stamp toll on solar eclipses.",
      choices: [
        AlignmentQuizChoice(
          id: "cc-1-rad", text: "The sky belongs to no treasury—distribute free lenses.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "cc-1-lib", text: "Fund public observatories via a tiny luxury-box fee.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "cc-1-mod", text: "Sell optional commemorative stamps for collectors.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "cc-1-con", text: "Do not invent absurd excises on natural shadows.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "cc-1-rea", text: "Declare totality a royal prerogative under guard.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "cc-2",
      category: .celestialCustoms,
      prompt: "The port authority has proposed an excise duty on imported moonlight.",
      choices: [
        AlignmentQuizChoice(
          id: "cc-2-rad", text: "Tear down the customs gates and dance in the silver.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "cc-2-lib", text: "Exempt rooftop gardens and nocturnal students.", ideology: .liberal
        ),
        AlignmentQuizChoice(
          id: "cc-2-mod", text: "Tax only bottled moonlight sold in apothecaries.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "cc-2-con", text: "Repeal the excise; stick to tangible cargo manifests.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "cc-2-rea", text: "Grant a crown monopoly on all lunar reflection.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "cc-3",
      category: .celestialCustoms,
      prompt: "Health inspectors recommend a fourteen-day quarantine against passing comet dust.",
      choices: [
        AlignmentQuizChoice(
          id: "cc-3-rad", text: "Embrace the stardust—eccentric waltzes liberate us.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "cc-3-lib", text: "Post voluntary advisories and keep dance halls open.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "cc-3-mod", text: "Sweep the boulevards gently after the comet passes.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "cc-3-con", text: "Issue sensible umbrella guidance without panic.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "cc-3-rea", text: "Shutter all windows and patrol the roofs at dusk.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "cc-4",
      category: .celestialCustoms,
      prompt: "Low-hanging clouds lingering past noon may soon owe coastal anchorage fees.",
      choices: [
        AlignmentQuizChoice(
          id: "cc-4-rad", text: "Abolish harbor tolls for ships and cumulus alike.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "cc-4-lib", text: "Credit rain clouds that water municipal parks.", ideology: .liberal
        ),
        AlignmentQuizChoice(
          id: "cc-4-mod", text: "Charge only thunderheads blocking the lighthouse.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "cc-4-con", text: "Keep maritime law focused on wooden hulls.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "cc-4-rea", text: "Fire ceremonial cannons to disperse unlicensed fog.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "cc-5",
      category: .celestialCustoms,
      prompt: "Officials want nocturnal aurora displays to carry a countersigned municipal ribbon.",
      choices: [
        AlignmentQuizChoice(
          id: "cc-5-rad", text: "Let the northern lights blaze without a single permit.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "cc-5-lib", text: "Host free civic viewing nights on the hilltops.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "cc-5-mod", text: "Publish a friendly municipal sky-watching calendar.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "cc-5-con", text: "Save the ribbon budget for streetcar maintenance.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "cc-5-rea", text: "Require formal evening dress for celestial viewing.",
          ideology: .reactionary),
      ]
    ),
  ]

  public static func questions(
    for category: TopicCategory,
    count: Int = 3
  ) -> [AlignmentQuizQuestion] {
    let available = allQuestions.filter { $0.category == category }
    let clampedCount = min(max(0, count), available.count)
    return Array(available.prefix(clampedCount))
  }

  public static func computeBase(
    answers: [Ideology],
    fallback: Ideology = .moderate
  ) -> Ideology {
    guard !answers.isEmpty else { return fallback }

    var counts: [Ideology: Int] = [:]
    var lastSeenIndex: [Ideology: Int] = [:]
    for (index, ideology) in answers.enumerated() {
      counts[ideology, default: 0] += 1
      lastSeenIndex[ideology] = index
    }

    var winner = fallback
    var bestCount = -1
    var bestLastIndex = -1
    for ideology in Ideology.allCases {
      guard let count = counts[ideology], let lastIndex = lastSeenIndex[ideology] else {
        continue
      }
      if count > bestCount || (count == bestCount && lastIndex > bestLastIndex) {
        winner = ideology
        bestCount = count
        bestLastIndex = lastIndex
      }
    }
    return winner
  }

  public static func computeProfile(
    answersByCategory: [TopicCategory: [Ideology]],
    defaultBase: Ideology = .moderate
  ) -> CategoryBaseProfile {
    var bases: [TopicCategory: Ideology] = [:]
    for category in TopicCategory.allCases {
      let answers = answersByCategory[category] ?? []
      bases[category] = computeBase(answers: answers, fallback: defaultBase)
    }
    return CategoryBaseProfile(bases: bases, defaultBase: defaultBase)
  }
}
