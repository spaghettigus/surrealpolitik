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
    // MARK: - Taxes & Currency (3 questions)
    AlignmentQuizQuestion(
      id: "v5-taxes-1",
      category: .monetarySurrealism,
      prompt:
        "Billionaire tycoons park golden zeppelins above the clouds to dodge city taxes. Your move?",
      choices: [
        AlignmentQuizChoice(
          id: "v5-taxes-1-rad",
          text: "Seize the zeppelins and fund free bread and housing for every ward.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-taxes-1-lib",
          text: "Levy a steep progressive wealth tax on every luxury airship.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-taxes-1-mod",
          text: "Close the cloud loophole with a modest flat mooring surcharge.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-taxes-1-con",
          text: "Keep airship taxes low so wealthy fleets keep hiring local crews.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-taxes-1-rea",
          text: "Grant hereditary tax immunity to noble zeppelin houses.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "v5-taxes-2",
      category: .monetarySurrealism,
      prompt:
        "City debt is crushing neighborhoods. Should the central bank print fresh notes to wipe it out?",
      choices: [
        AlignmentQuizChoice(
          id: "v5-taxes-2-rad",
          text: "Cancel the bankers' debt outright and issue public labor credits.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-taxes-2-lib",
          text: "Mint targeted public-works notes to refinance schools and clinics.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-taxes-2-mod",
          text: "Stretch repayment over twenty years with a strict audit board.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-taxes-2-con",
          text: "Cut municipal spending and defend a hard bullion-backed currency.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-taxes-2-rea",
          text: "Lock the mint vaults and let creditors foreclose on spendthrift wards.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "v5-taxes-3",
      category: .monetarySurrealism,
      prompt:
        "A gilded brokerage run by monocled pelicans just collapsed, threatening city savings.",
      choices: [
        AlignmentQuizChoice(
          id: "v5-taxes-3-rad",
          text: "Jail the pelicans, make depositors whole, and nationalize the bank.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-taxes-3-lib",
          text: "Insure small savers and break up speculative brokerage houses.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-taxes-3-mod",
          text: "Broker a supervised rescue loan repaid with strict reserve rules.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-taxes-3-con",
          text: "Let the failed brokerage go bankrupt without taxpayer bailouts.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-taxes-3-rea",
          text: "Shield the grand banking syndicate from lawsuits to preserve order.",
          ideology: .reactionary),
      ]
    ),

    // MARK: - Labor & Infrastructure (3 questions)
    AlignmentQuizQuestion(
      id: "v5-labor-1",
      category: .impossibleTransit,
      prompt:
        "The clockwork tram union shuts down the city demanding a four-day workweek at full pay.",
      choices: [
        AlignmentQuizChoice(
          id: "v5-labor-1-rad",
          text: "Hand the tram lines to the union and pass a four-day week for all.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-labor-1-lib",
          text: "Back the union's shorter hours and raise overtime pay by statute.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-labor-1-mod",
          text: "Bring both sides to arbitration for a phased four-and-a-half-day week.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-labor-1-con",
          text: "Keep the five-day schedule so transit fares and payrolls stay lean.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-labor-1-rea",
          text: "Outlaw transit strikes and draft conductors back onto the rails.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "v5-labor-2",
      category: .impossibleTransit,
      prompt:
        "A private toll baron offers to buy the crumbling public harbor bridge and charge every cart.",
      choices: [
        AlignmentQuizChoice(
          id: "v5-labor-2-rad",
          text: "Reject the baron, tax his mansions, and keep the bridge free forever.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-labor-2-lib",
          text: "Keep the bridge public and issue municipal bonds to rebuild it.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-labor-2-mod",
          text: "Hire private builders on a fixed contract while keeping public ownership.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-labor-2-con",
          text: "Lease the bridge to the baron if he caps tolls and pays all repairs.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-labor-2-rea",
          text: "Sell the crossing outright and let the baron set tolls as he pleases.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "v5-labor-3",
      category: .impossibleTransit,
      prompt:
        "Marble palaces sit half-empty on Millionaire Row while dockers sleep three to a stairwell. Your zoning decree?",
      choices: [
        AlignmentQuizChoice(
          id: "v5-labor-3-rad",
          text: "Convert vacant marble estates into rent-capped worker cooperatives.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-labor-3-lib",
          text: "Require every new luxury block to include subsidized family flats.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-labor-3-mod",
          text: "Offer density bonuses for mixed-income housing near tram stops.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-labor-3-con",
          text: "Protect neighborhood zoning and let developers build on outer lots.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-labor-3-rea",
          text: "Bar tenements from grand avenues to preserve aristocratic districts.",
          ideology: .reactionary),
      ]
    ),

    // MARK: - Speech & Culture (3 questions)
    AlignmentQuizQuestion(
      id: "v5-speech-1",
      category: .publicSpectacle,
      prompt:
        "A scandalous midnight jazz play ruthlessly mocks the Velvet Senate. Senators demand a ban.",
      choices: [
        AlignmentQuizChoice(
          id: "v5-speech-1-rad",
          text: "Protect the play and stage free street encores outside the Senate.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-speech-1-lib",
          text: "Defend full free speech; politicians have no right to censor satire.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-speech-1-mod",
          text: "Keep the play legal with an adult-only notice posted at the box office.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-speech-1-con",
          text: "Enforce public decency bylaws and fine theaters that cross the line.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-speech-1-rea",
          text: "Padlock the playhouse and arrest the playwright for sedition.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "v5-speech-2",
      category: .publicSpectacle,
      prompt:
        "One press baron just bought all nine morning broadsheets and prints only his own speeches.",
      choices: [
        AlignmentQuizChoice(
          id: "v5-speech-2-rad",
          text: "Break up the syndicate and hand three presses to worker newsrooms.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-speech-2-lib",
          text: "Enforce antitrust caps so no owner can hold more than two papers.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-speech-2-mod",
          text: "Mandate equal-time rebuttal columns and transparent ad ledgers.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-speech-2-con",
          text: "Let readers vote with their pennies and launch rival broadsheets.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-speech-2-rea",
          text: "Charter one official state gazette to keep public news disciplined.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "v5-speech-3",
      category: .publicSpectacle,
      prompt:
        "Cubist street painters splash neon trombones across every factory brick wall while dukes faint. Fund them?",
      choices: [
        AlignmentQuizChoice(
          id: "v5-speech-3-rad",
          text: "Fund neighborhood mural guilds on every blank factory wall.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-speech-3-lib",
          text: "Award public arts grants through an independent citizen jury.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-speech-3-mod",
          text: "Match private arts donations penny for penny with a modest cap.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-speech-3-con",
          text: "End taxpayer art grants and let patrons buy the paintings they love.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-speech-3-rea",
          text: "Whitewash modernist murals and commission only classical hero busts.",
          ideology: .reactionary),
      ]
    ),

    // MARK: - Power & Courts (3 questions)
    AlignmentQuizQuestion(
      id: "v5-power-1",
      category: .parlorBureaucracy,
      prompt:
        "Diamond-cufflink corporate lobbyists crowd parliament halls handing out fat campaign envelopes.",
      choices: [
        AlignmentQuizChoice(
          id: "v5-power-1-rad",
          text: "Ban all private campaign money and fund elections strictly publicly.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-power-1-lib",
          text: "Cap donations tightly and bar lobbyists from legislative floors.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-power-1-mod",
          text: "Require real-time public donor ledgers and a two-year cooling rule.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-power-1-con",
          text: "Keep petitioning open; citizens and guilds may back any candidate.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-power-1-rea",
          text: "Reserve formal floor counsel for grand chambers of commerce.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "v5-power-2",
      category: .parlorBureaucracy,
      prompt:
        "Police chiefs want secret telegraph wiretaps without asking a judge for a warrant first.",
      choices: [
        AlignmentQuizChoice(
          id: "v5-power-2-rad",
          text: "Outlaw secret wiretaps completely and dismantle the spy bureau.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-power-2-lib",
          text: "Require a sworn judicial warrant and notify targets afterward.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-power-2-mod",
          text: "Require warrants normally, with a forty-eight-hour emergency review.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-power-2-con",
          text: "Give prosecutors broad wiretap leeway against organized rackets.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-power-2-rea",
          text: "Authorize permanent warrantless monitoring of all civic wires.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "v5-power-3",
      category: .parlorBureaucracy,
      prompt:
        "Elderly lords hold lifetime seats in the Velvet Senate and veto popular bills from velvet chairs.",
      choices: [
        AlignmentQuizChoice(
          id: "v5-power-3-rad",
          text: "Abolish the Velvet Senate and elect one recallable people's assembly.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-power-3-lib",
          text: "Replace lifetime appointments with direct elections and term limits.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-power-3-mod",
          text: "Set mandatory retirement ages and let the lower house override vetoes.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-power-3-con",
          text: "Keep the upper chamber's long terms as a brake on passing fads.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-power-3-rea",
          text: "Strengthen hereditary lifetime seats to guard constitutional rank.",
          ideology: .reactionary),
      ]
    ),

    // MARK: - Borders & Empire (3 questions)
    AlignmentQuizQuestion(
      id: "v5-borders-1",
      category: .celestialCustoms,
      prompt:
        "Factory owners demand 200% tariffs on cheaper foreign clockwork imports flooding the docks.",
      choices: [
        AlignmentQuizChoice(
          id: "v5-borders-1-rad",
          text: "Replace trade wars with cross-border labor standards for all workers.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-borders-1-lib",
          text: "Keep ports open and fund retraining grants for displaced machinists.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-borders-1-mod",
          text: "Impose modest temporary duties only against dumped foreign goods.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-borders-1-con",
          text: "Raise strong protective tariffs to shield domestic workshops.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-borders-1-rea",
          text: "Seal the piers with 200% duties and ban foreign clockwork outright.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "v5-borders-2",
      category: .celestialCustoms,
      prompt:
        "Ships of stateless immigrant artisans arrive at the harbor seeking shelter and workshop permits.",
      choices: [
        AlignmentQuizChoice(
          id: "v5-borders-2-rad",
          text: "Open the harbor wide with immediate citizenship and housing aid.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-borders-2-lib",
          text: "Grant swift asylum, work permits, and language classes at the pier.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-borders-2-mod",
          text: "Admit vetted artisans under annual quotas tied to local guild needs.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-borders-2-con",
          text: "Tighten border checks and admit only sponsored skilled specialists.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-borders-2-rea",
          text: "Build a brass sea wall and turn every foreign vessel back to sea.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "v5-borders-3",
      category: .celestialCustoms,
      prompt:
        "Admirals urge sending ironclad gunboats to seize a rival republic's lucrative spice island.",
      choices: [
        AlignmentQuizChoice(
          id: "v5-borders-3-rad",
          text: "Refuse imperial war, slash the naval budget, and back island self-rule.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-borders-3-lib",
          text: "Resolve the shipping dispute at an international arbitration court.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-borders-3-mod",
          text: "Patrol neutral sea lanes while negotiating a joint trade treaty.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-borders-3-con",
          text: "Park gunboats offshore to force favorable spice tariffs by leverage.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-borders-3-rea",
          text: "Hoist the imperial flag on the island and annex the entire harbor.",
          ideology: .reactionary),
      ]
    ),

    // MARK: - Land & Industry (3 questions)
    AlignmentQuizQuestion(
      id: "v5-industry-1",
      category: .landAndIndustry,
      prompt:
        "Coal barons blanket tenement roofs in choking sepia smog while posting record quarterly profits.",
      choices: [
        AlignmentQuizChoice(
          id: "v5-industry-1-rad",
          text: "Shut down dirty pits, fine owners severely, and socialize clean power.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-industry-1-lib",
          text: "Tax every ton of soot and fund rooftop filters plus asthma clinics.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-industry-1-mod",
          text: "Phase in smokestack scrubbers over five years with modest tax credits.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-industry-1-con",
          text: "Use voluntary industry pledges so factory output stays competitive.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-industry-1-rea",
          text: "Repeal smoke ordinances; soot is the perfume of industrial might.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "v5-industry-2",
      category: .landAndIndustry,
      prompt:
        "Strip-mining magnates bid millions to buy the city's last royal green park for copper ore.",
      choices: [
        AlignmentQuizChoice(
          id: "v5-industry-2-rad",
          text: "Forbid mining forever and expand public commons across unused estates.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-industry-2-lib",
          text: "Protect the entire park permanently as a civic wildlife sanctuary.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-industry-2-mod",
          text: "Keep the park intact and offer regulated leases on barren outer hills.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-industry-2-con",
          text: "Allow deep-shaft mining on one edge if magnates replant the trees.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-industry-2-rea",
          text: "Auction the whole park to the highest syndicate for copper revenue.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "v5-industry-3",
      category: .landAndIndustry,
      prompt:
        "Mill owners employ ten-year-olds inside roaring steam-powered hat presses to keep prices low.",
      choices: [
        AlignmentQuizChoice(
          id: "v5-industry-3-rad",
          text: "Outlaw child labor immediately, jail violators, and fund free schools.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-industry-3-lib",
          text: "Ban factory shifts under sixteen and deploy surprise mill inspectors.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-industry-3-mod",
          text: "Bar dangerous machinery under sixteen while allowing light shop chores.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-industry-3-con",
          text: "Let local magistrates and parents set safe apprenticeship hours.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-industry-3-rea",
          text: "Keep factory floors unregulated; early toil builds sturdy character.",
          ideology: .reactionary),
      ]
    ),

    // MARK: - Health & Welfare (3 questions)
    AlignmentQuizQuestion(
      id: "v5-welfare-1",
      category: .healthAndWelfare,
      prompt:
        "Snake-oil patent-medicine barons charge a month's wages for clinics while workers go untreated.",
      choices: [
        AlignmentQuizChoice(
          id: "v5-welfare-1-rad",
          text: "Replace for-profit clinics with free universal public hospitals.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-welfare-1-lib",
          text: "Create a public health option and cap prices on real medicines.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-welfare-1-mod",
          text: "Subsidize private coverage for low earners and ban fake tonics.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-welfare-1-con",
          text: "Keep hospitals private and rely on fraternal mutual-aid societies.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-welfare-1-rea",
          text: "End medical licensing boards and let buyers judge every tonic.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "v5-welfare-2",
      category: .healthAndWelfare,
      prompt:
        "Working apprentices are buried under crushing academy tuition debts owed to gilded lenders.",
      choices: [
        AlignmentQuizChoice(
          id: "v5-welfare-2-rad",
          text: "Cancel all student debts and make every trade academy tuition-free.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-welfare-2-lib",
          text: "Forgive debt for working families and cap loan interest near zero.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-welfare-2-mod",
          text: "Tie monthly payments to actual wages and expand need-based grants.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-welfare-2-con",
          text: "Honor signed contracts; taxpayers should not pay private tuition.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-welfare-2-rea",
          text: "Garnish delinquent wages and reserve academies for paying families.",
          ideology: .reactionary),
      ]
    ),
    AlignmentQuizQuestion(
      id: "v5-welfare-3",
      category: .healthAndWelfare,
      prompt:
        "Silver-haired dockers face the poorhouse while gilded earls pass yacht fleets untaxed. Fund old-age pensions?",
      choices: [
        AlignmentQuizChoice(
          id: "v5-welfare-3-rad",
          text: "Tax grand estates heavily and guarantee dignified pensions for all.",
          ideology: .radical),
        AlignmentQuizChoice(
          id: "v5-welfare-3-lib",
          text: "Fund a universal social pension with progressive inheritance brackets.",
          ideology: .liberal),
        AlignmentQuizChoice(
          id: "v5-welfare-3-mod",
          text: "Pair modest payroll pensions with tax-favored personal savings books.",
          ideology: .moderate),
        AlignmentQuizChoice(
          id: "v5-welfare-3-con",
          text: "Protect family inheritances and encourage private retirement annuities.",
          ideology: .conservative),
        AlignmentQuizChoice(
          id: "v5-welfare-3-rea",
          text: "Abolish estate taxes; old age is a family duty, not a state stipend.",
          ideology: .reactionary),
      ]
    ),
  ]

  /// All 110 permutations of `[0, 1, 2, 3, 4]` that are neither circularly ascending
  /// (any rotation of `[0, 1, 2, 3, 4]`) nor circularly descending (any rotation of `[4, 3, 2, 1, 0]`).
  private static let nonCyclicFivePermutations: [[Int]] = {
    var result: [[Int]] = []
    result.reserveCapacity(110)

    func isCyclic(_ perm: [Int]) -> Bool {
      let step = (perm[1] - perm[0] + 5) % 5
      guard step == 1 || step == 4 else { return false }
      for i in 1..<5 {
        if (perm[(i + 1) % 5] - perm[i] + 5) % 5 != step {
          return false
        }
      }
      return true
    }

    func generate(_ current: [Int], _ used: Int) {
      if current.count == 5 {
        if !isCyclic(current) {
          result.append(current)
        }
        return
      }
      for value in 0..<5 where (used & (1 << value)) == 0 {
        generate(current + [value], used | (1 << value))
      }
    }

    generate([], 0)
    return result
  }()

  public static func questions(
    for category: TopicCategory,
    count: Int = 3
  ) -> [AlignmentQuizQuestion] {
    let available = allQuestions.filter { $0.category == category }
    let clampedCount = min(max(0, count), available.count)
    return Array(available.prefix(clampedCount))
  }

  /// Deterministically shuffles a question's choices using a stable FNV-1a hash of `question.id`
  /// drawn from the 110 non-cyclic permutations of 5 choices so blind-quiz respondents can never
  /// infer the ideology circle order (rotated or reversed) from choice positions.
  public static func shuffledChoices(for question: AlignmentQuizQuestion) -> [AlignmentQuizChoice] {
    guard question.choices.count > 1 else { return question.choices }
    var hash: UInt64 = 14_695_981_039_346_656_037
    for byte in question.id.utf8 {
      hash ^= UInt64(byte)
      hash &*= 1_099_511_628_211
    }
    if question.choices.count == 5 {
      let permutation = nonCyclicFivePermutations[
        Int(hash % UInt64(nonCyclicFivePermutations.count))]
      return permutation.map { question.choices[$0] }
    }
    var rng = SeededRandomNumberGenerator(seed: hash == 0 ? 1 : hash)
    var result = question.choices
    result.shuffle(using: &rng)
    return result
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
