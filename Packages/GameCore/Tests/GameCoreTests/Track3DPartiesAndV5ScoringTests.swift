import Foundation
import GameCore
import Testing

@Suite("Track 3D: 7 Categories, 8 Political Parties, Blind Quiz, & RuleSet v5 Dual Scoring")
struct Track3DPartiesAndV5ScoringTests {

  // MARK: - 1. Political Parties & Qualification Rules

  @Test(
    "All 8 political parties have exact qualification rules, edge cases, and non-empty guarantee")
  func partyQualificationRulesAndNonEmptyGuarantee() {
    #expect(PoliticalPartyCatalog.all.count == 8)
    #expect(TopicCategory.allCases.count == 7)

    // 1. Bread & Barricades Syndicate: compass <= 8 AND (Taxes == .radical || Labor == .radical)
    let syndicateQual = CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .radical,
        .impossibleTransit: .liberal,
        .publicSpectacle: .liberal,
        .parlorBureaucracy: .liberal,
        .celestialCustoms: .moderate,
        .landAndIndustry: .liberal,
        .healthAndWelfare: .moderate,
      ]
    )
    #expect(PoliticalPartyCatalog.compassTotal(for: syndicateQual) == 8)
    #expect(PoliticalPartyCatalog.breadAndBarricades.isQualified(by: syndicateQual))

    let syndicateFailCompass = CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .radical,
        .impossibleTransit: .liberal,
        .publicSpectacle: .liberal,
        .parlorBureaucracy: .moderate,
        .celestialCustoms: .moderate,
        .landAndIndustry: .liberal,
        .healthAndWelfare: .moderate,
      ]
    )
    #expect(PoliticalPartyCatalog.compassTotal(for: syndicateFailCompass) == 9)
    #expect(!PoliticalPartyCatalog.breadAndBarricades.isQualified(by: syndicateFailCompass))

    let syndicateFailNoEconRadical = CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .liberal,
        .impossibleTransit: .liberal,
        .publicSpectacle: .radical,
        .parlorBureaucracy: .radical,
        .celestialCustoms: .radical,
        .landAndIndustry: .radical,
        .healthAndWelfare: .radical,
      ]
    )
    #expect(PoliticalPartyCatalog.compassTotal(for: syndicateFailNoEconRadical) == 2)
    #expect(!PoliticalPartyCatalog.breadAndBarricades.isQualified(by: syndicateFailNoEconRadical))

    // 2. Civic Lantern League: compass in 5...13 AND >= 4 radical/liberal
    let lanternQual = CategoryBaseProfile.uniform(.liberal)
    #expect(PoliticalPartyCatalog.compassTotal(for: lanternQual) == 7)
    #expect(PoliticalPartyCatalog.civicLanternLeague.isQualified(by: lanternQual))
    #expect(!PoliticalPartyCatalog.civicLanternLeague.isQualified(by: .uniform(.radical)))

    // 3. Velvet Technocrat Caucus: compass in 10...18 AND (>= 2 moderate OR >= 5 within dist 1 of moderate)
    let techQual = CategoryBaseProfile.uniform(.moderate)
    #expect(PoliticalPartyCatalog.compassTotal(for: techQual) == 14)
    #expect(PoliticalPartyCatalog.velvetTechnocratCaucus.isQualified(by: techQual))

    // 4. Brass Ledger Union: compass in 15...23 AND Taxes right AND (Power right || Industry right)
    let ledgerQual = CategoryBaseProfile.uniform(.conservative)
    #expect(PoliticalPartyCatalog.compassTotal(for: ledgerQual) == 21)
    #expect(PoliticalPartyCatalog.brassLedgerUnion.isQualified(by: ledgerQual))

    // 5. Iron Monocle Order: compass >= 20 AND reactionary on Borders || Power || Speech
    let monocleQual = CategoryBaseProfile.uniform(.reactionary)
    #expect(PoliticalPartyCatalog.compassTotal(for: monocleQual) == 28)
    #expect(PoliticalPartyCatalog.ironMonocleOrder.isQualified(by: monocleQual))

    // 6. Wildcard Libertine Front: >= 2 civil left AND >= 2 economic right
    let libertineQual = CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .conservative,
        .impossibleTransit: .conservative,
        .publicSpectacle: .radical,
        .parlorBureaucracy: .radical,
        .celestialCustoms: .liberal,
        .landAndIndustry: .conservative,
        .healthAndWelfare: .moderate,
      ]
    )
    #expect(PoliticalPartyCatalog.wildcardLibertineFront.isQualified(by: libertineQual))
    #expect(!PoliticalPartyCatalog.fortressGuildPopulists.isQualified(by: libertineQual))

    // 7. Fortress Guild Populists: >= 2 worker left AND >= 2 order right
    let fortressQual = CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .radical,
        .impossibleTransit: .liberal,
        .publicSpectacle: .conservative,
        .parlorBureaucracy: .conservative,
        .celestialCustoms: .reactionary,
        .landAndIndustry: .moderate,
        .healthAndWelfare: .liberal,
      ]
    )
    #expect(PoliticalPartyCatalog.fortressGuildPopulists.isQualified(by: fortressQual))
    #expect(!PoliticalPartyCatalog.wildcardLibertineFront.isQualified(by: fortressQual))

    // 8. Grand Maverick Coalition always qualifies and dynamically mirrors overallAlignment
    for ideology in Ideology.allCases {
      let uniform = CategoryBaseProfile.uniform(ideology)
      #expect(PoliticalPartyCatalog.grandMaverickCoalition.isQualified(by: uniform))
      let maverickPlatform = PoliticalPartyCatalog.grandMaverickCoalition.platformProfile(
        for: uniform)
      #expect(maverickPlatform == .uniform(ideology))
    }

    // 600 randomized 7-category profiles (including extreme split-tickets) ALWAYS have >= 1 qualified party
    var rng = SeededRandomNumberGenerator(seed: 2026_03)
    for _ in 0..<600 {
      var bases: [TopicCategory: Ideology] = [:]
      for category in TopicCategory.allCases {
        bases[category] = Ideology.allCases.randomElement(using: &rng) ?? .moderate
      }
      let profile = CategoryBaseProfile(bases: bases)
      let qualified = PoliticalPartyCatalog.qualifiedParties(for: profile)
      #expect(!qualified.isEmpty)
      #expect(qualified.contains(PoliticalPartyCatalog.grandMaverickCoalition))

      let resolved = PoliticalPartyCatalog.resolve(partyId: "unknown_party", for: profile)
      #expect(resolved.isQualified(by: profile))
      let best = PoliticalPartyCatalog.bestMatch(for: profile)
      #expect(best == resolved)
    }

    // evaluateQuiz returns consistent compassTotal, qualifiedParties, statuses, and recommendedParty
    let evaluation = PoliticalPartyCatalog.evaluateQuiz(
      answersByCategory: [
        .monetarySurrealism: [.conservative, .conservative, .conservative],
        .impossibleTransit: [.conservative, .conservative, .moderate],
        .publicSpectacle: [.radical, .radical, .liberal],
        .parlorBureaucracy: [.radical, .liberal, .radical],
        .celestialCustoms: [.liberal, .liberal, .moderate],
        .landAndIndustry: [.conservative, .reactionary, .conservative],
        .healthAndWelfare: [.moderate, .moderate, .conservative],
      ]
    )
    #expect(evaluation.qualifiedParties.contains(PoliticalPartyCatalog.wildcardLibertineFront))
    #expect(evaluation.recommendedParty == PoliticalPartyCatalog.wildcardLibertineFront)
    #expect(evaluation.partyStatuses.count == 8)
  }

  // MARK: - 2. RuleSet v5 Dual Scoring & First to 15 (30 Half-Points)

  @Test("RuleSet v5 presets and exact 1/2/3 (2/4/6 half-pt) dual personal + party scoring")
  func v5PresetsAndDualScoring() throws {
    #expect(RuleSet.currentVersion == 5)
    for preset in [
      RuleSet.v5Offline, RuleSet.v5Online, RuleSet.v5PracticeTimed, RuleSet.v5PracticeAccessible,
    ] {
      #expect(preset.version == 5)
      #expect(preset.categoriesPerMatch == 5)
      #expect(preset.questionsPerCategory == 3)
      #expect(preset.standardTurns == 15)
      #expect(preset.maxSuddenDeathTurns == 3)
      #expect(preset.useDualPartyScoring == true)
      #expect(preset.unalignedWinHalfPoints == 2)
      #expect(preset.personalMatchBonusHalfPoints == 2)
      #expect(preset.partyMatchBonusHalfPoints == 2)
      #expect(preset.targetHalfPoints == 30)
      #expect(preset.autoPickOnTimeout == true)
      #expect(preset.fastForwardAutoPickThreshold == 2)
    }
    #expect(RuleSet.v5Offline.turnTimeLimitMilliseconds == nil)
    #expect(RuleSet.v5Online.turnTimeLimitMilliseconds == 20_000)
    #expect(RuleSet.v5PracticeTimed.turnTimeLimitMilliseconds == 20_000)
    #expect(RuleSet.v5PracticeAccessible.turnTimeLimitMilliseconds == 45_000)

    let rules = RuleSet.v5Offline

    // Stacked loadout (personal == .radical, party == .radical): +3 (6 half-pts) on .radical, +1 (2) elsewhere
    #expect(
      Scoring.halfPointsForWin(pick: .radical, base: .radical, partyBase: .radical, rules: rules)
        == 6)
    #expect(
      Scoring.halfPointsForWin(pick: .liberal, base: .radical, partyBase: .radical, rules: rules)
        == 2)
    #expect(
      Scoring.halfPointsForWin(
        pick: .conservative, base: .radical, partyBase: .radical, rules: rules) == 2)

    // Split loadout (personal == .radical, party == .liberal): +2 (4) on .radical, +2 (4) on .liberal, +1 (2) elsewhere
    #expect(
      Scoring.halfPointsForWin(pick: .radical, base: .radical, partyBase: .liberal, rules: rules)
        == 4)
    #expect(
      Scoring.halfPointsForWin(pick: .liberal, base: .radical, partyBase: .liberal, rules: rules)
        == 4)
    #expect(
      Scoring.halfPointsForWin(pick: .moderate, base: .radical, partyBase: .liberal, rules: rules)
        == 2)

    // Ties always award 0
    let tie = Scoring.scoreTurn(
      p1Move: .radical,
      p2Move: .radical,
      p1Base: .radical,
      p2Base: .radical,
      p1PartyBase: .radical,
      p2PartyBase: .radical,
      rules: rules
    )
    #expect(tie.p1HalfPoints == 0 && tie.p2HalfPoints == 0)

    // DualStanceAlignment badges & crowd cues
    #expect(
      DebateResponses.dualAlignment(pick: .radical, categoryBase: .radical, partyBase: .radical)
        .badgeLabel == "BASE & PARTY · +3")
    #expect(
      DebateResponses.dualAlignment(pick: .radical, categoryBase: .radical, partyBase: .liberal)
        .badgeLabel == "YOUR STANCE · +2")
    #expect(
      DebateResponses.dualAlignment(pick: .liberal, categoryBase: .radical, partyBase: .liberal)
        .badgeLabel == "PARTY LINE · +2")
    #expect(
      DebateResponses.dualAlignment(pick: .moderate, categoryBase: .radical, partyBase: .liberal)
        .badgeLabel == "CROSSED THE AISLE · +1")

    // First-to-15 (30 half-points) knockout in 5 stacked +3 wins!
    var state = MatchState(
      p1Base: .radical,
      p2Base: .liberal,
      rules: RuleSet(
        version: 5,
        categoriesPerMatch: 5,
        questionsPerCategory: 3,
        standardTurns: 15,
        enforceDialWindow: false,
        targetHalfPoints: 30,
        autoPickOnTimeout: true,
        fastForwardAutoPickThreshold: 2,
        useDualPartyScoring: true
      ),
      p1PartyId: PoliticalPartyCatalog.grandMaverickCoalitionID,
      p2PartyId: PoliticalPartyCatalog.grandMaverickCoalitionID
    )
    #expect(state.p1PartyBases != nil)
    #expect(state.p2PartyBases != nil)
    #expect(state.visibleState(for: .playerOne).myPartyBase == .radical)
    #expect(state.visibleState(for: .playerOne).opponentPartyBase == .liberal)

    for turn in 0..<5 {
      state = try MatchReducer.reduce(
        state: state, event: .submitMove(seat: .playerOne, turnIndex: turn, ideology: .radical)
      ).state
      let (next, res) = try MatchReducer.reduce(
        state: state, event: .submitMove(seat: .playerTwo, turnIndex: turn, ideology: .liberal)
      )
      state = next
      #expect(res?.p1DeltaHalfPoints == 6)
      #expect(res?.p1PartyBase == .radical)
      #expect(res?.p2PartyBase == .liberal)
      #expect(res?.visible(for: .playerOne).yourPartyBase == .radical)
      #expect(res?.visible(for: .playerOne).opponentPartyBase == .liberal)
    }
    #expect(state.p1HalfPoints == 30)
    #expect(state.phase == .finished(.winner(.playerOne)))
    #expect(state.endReason == .completed)
    #expect(state.history.count == 5)
  }

  // MARK: - 3. Legacy v3 & v4 Codable Backward Compatibility

  @Test("Legacy 5-category profile and v4 JSON decode cleanly with v4 scoring preserved")
  func legacy5CategoryAndV4BackwardCompatibility() throws {
    // Legacy 5-category JSON (missing landAndIndustry & healthAndWelfare)
    let legacyProfileJSON = """
      {
        "bases": {
          "monetarySurrealism": 0,
          "impossibleTransit": 1,
          "publicSpectacle": 2,
          "parlorBureaucracy": 3,
          "celestialCustoms": 4
        },
        "defaultBase": 2
      }
      """
    let profile = try JSONDecoder().decode(
      CategoryBaseProfile.self, from: Data(legacyProfileJSON.utf8))
    #expect(profile.base(for: .monetarySurrealism) == .radical)
    #expect(profile.base(for: .celestialCustoms) == .reactionary)
    #expect(profile.base(for: .landAndIndustry) == .moderate)
    #expect(profile.base(for: .healthAndWelfare) == .moderate)

    // Legacy v4 RuleSet JSON (missing useDualPartyScoring & v5 bonus fields)
    let legacyV4RuleSetJSON = """
      {
        "version": 4,
        "categoriesPerMatch": 5,
        "questionsPerCategory": 3,
        "standardTurns": 15,
        "maxSuddenDeathTurns": 3,
        "baseWinHalfPoints": 4,
        "adjacentWinHalfPoints": 2,
        "farWinHalfPoints": 1,
        "missedTurnOpponentHalfPoints": 2,
        "samePickHalfPoints": 0,
        "turnTimeLimitMilliseconds": 20000,
        "enforceDialWindow": true,
        "targetHalfPoints": 24,
        "autoPickOnTimeout": true,
        "fastForwardAutoPickThreshold": 2
      }
      """
    let decodedV4 = try JSONDecoder().decode(
      RuleSet.self, from: Data(legacyV4RuleSetJSON.utf8))
    #expect(decodedV4 == RuleSet.v4Online)
    #expect(decodedV4.useDualPartyScoring == false)

    // v4 scoring remains exact 4/2/1
    #expect(
      Scoring.halfPointsForWin(
        pick: .radical, base: .radical, partyBase: .radical, rules: decodedV4)
        == 4)
    #expect(
      Scoring.halfPointsForWin(
        pick: .liberal, base: .radical, partyBase: .liberal, rules: decodedV4)
        == 2)
    #expect(
      Scoring.halfPointsForWin(
        pick: .moderate, base: .radical, partyBase: .moderate, rules: decodedV4) == 1)
  }

  // MARK: - 4. Blind Quiz Determinism, Shuffled Ordering & Zero Em Dashes

  @Test("21-question blind quiz shuffles non-monotonically and entire catalog has zero em dashes")
  func blindQuizAndZeroEmDashesAcrossAllProse() {
    #expect(AlignmentQuiz.allQuestions.count == 21)

    var firstIdeologies: Set<Ideology> = []
    var nonMonotonicCount = 0

    for question in AlignmentQuiz.allQuestions {
      #expect(!question.prompt.contains("—"), "Em dash in quiz prompt \(question.id)")
      #expect(question.choices.count == 5)

      let shuffledA = AlignmentQuiz.shuffledChoices(for: question)
      let shuffledB = AlignmentQuiz.shuffledChoices(for: question)
      #expect(shuffledA == shuffledB)
      #expect(Set(shuffledA.map(\.ideology)) == Set(Ideology.allCases))
      if let first = shuffledA.first?.ideology {
        firstIdeologies.insert(first)
      }
      if shuffledA.map(\.ideology.rawValue) != [0, 1, 2, 3, 4] {
        nonMonotonicCount += 1
      }

      for choice in question.choices {
        #expect(
          choice.text.count <= 95,
          "Choice \(choice.id) too long (\(choice.text.count)): \(choice.text)")
        #expect(!choice.text.contains("—"), "Em dash in quiz choice \(choice.id)")
      }
    }

    #expect(firstIdeologies.count >= 4, "Shuffled blind choices should start on varied ideologies")
    #expect(nonMonotonicCount == 21, "Every blind quiz question must be non-monotonic")

    // Verify all 21 IDs are fresh v5-* IDs and ZERO shuffled orders are circularly ascending or descending
    for question in AlignmentQuiz.allQuestions {
      #expect(question.id.hasPrefix("v5-"), "Quiz ID must use fresh v5-* prefix: \(question.id)")
      for choice in question.choices {
        #expect(choice.id.hasPrefix("v5-"), "Choice ID must use fresh v5-* prefix: \(choice.id)")
      }
      let rawOrder = AlignmentQuiz.shuffledChoices(for: question).map(\.ideology.rawValue)
      let diffs = (0..<5).map { (rawOrder[($0 + 1) % 5] - rawOrder[$0] + 5) % 5 }
      #expect(!diffs.allSatisfy { $0 == 1 }, "Question \(question.id) is circularly ascending")
      #expect(!diffs.allSatisfy { $0 == 4 }, "Question \(question.id) is circularly descending")
    }

    // Zero em dashes in all 8 political parties
    for party in PoliticalPartyCatalog.all {
      #expect(!party.name.contains("—"))
      #expect(!party.shortName.contains("—"))
      #expect(!party.tagline.contains("—"))
      #expect(!party.requirementsSummary.contains("—"))
    }

    // Zero em dashes in all 63 debate prompts & all 945 debate response lines
    #expect(DebatePrompts.all.count == 63)
    var responseCount = 0
    for prompt in DebatePrompts.all {
      #expect(!prompt.headline.contains("—"))
      #expect(!prompt.detail.contains("—"))
      #expect(prompt.headline.count <= 85)
      for ideology in Ideology.allCases {
        for tier in LoyaltyTier.allCases {
          let lines = DebateResponses.catalog[prompt.id]?[ideology]?.lines(for: tier) ?? []
          #expect(!lines.isEmpty)
          for line in lines {
            responseCount += 1
            #expect(!line.contains("—"))
            #expect(line.count <= 105, "Line > 105 chars (\(line.count)) in \(prompt.id): \(line)")
          }
        }
      }
    }
    #expect(responseCount >= 945)

    // Zero em dashes in DualStanceAlignment badges & cues
    for alignment in DualStanceAlignment.allCases {
      #expect(!alignment.badgeLabel.contains("—"))
      #expect(!alignment.crowdCue.contains("—"))
    }
  }

  // MARK: - 5. 5-of-7 Topic Schedule Prioritizing Sitting-Out Categories Across Best-of-3

  @Test(
    "5-of-7 schedule prioritizes sitting-out categories across Best-of-3 with 100% unique prompts")
  func fiveOfSevenRematchSchedulePrioritizesSittingOutCategories() {
    var rng = SeededRandomNumberGenerator(seed: 1929)
    var seenPromptIds: Set<String> = []

    // Game 1: 5 of 7 categories
    let game1 = TopicSchedule.make(
      categoriesCount: 5,
      questionsPerCategory: 3,
      suddenDeathTurns: 3,
      using: &rng,
      excludedPromptIds: seenPromptIds
    )
    let game1Categories = Set(game1.blocks.map(\.category))
    #expect(game1Categories.count == 5)
    let satOutGame1 = Set(TopicCategory.allCases).subtracting(game1Categories)
    #expect(satOutGame1.count == 2)
    for prompt in game1.allStandardPrompts {
      #expect(seenPromptIds.insert(prompt.id).inserted)
    }

    // Game 2 (Double Down 2x): MUST include both categories that sat out Game 1
    let game2 = TopicSchedule.make(
      categoriesCount: 5,
      questionsPerCategory: 3,
      suddenDeathTurns: 3,
      using: &rng,
      excludedPromptIds: seenPromptIds,
      priorCategories: game1Categories
    )
    let game2Categories = Set(game2.blocks.map(\.category))
    #expect(game2Categories.count == 5)
    #expect(satOutGame1.isSubset(of: game2Categories))
    let satOutGame2 = Set(TopicCategory.allCases).subtracting(game2Categories)
    #expect(satOutGame2.count == 2)
    for prompt in game2.allStandardPrompts {
      #expect(seenPromptIds.insert(prompt.id).inserted)
    }

    // Game 3 (REALPOLITIK 3x): MUST include both categories that sat out Game 2
    let game3 = TopicSchedule.make(
      categoriesCount: 5,
      questionsPerCategory: 3,
      suddenDeathTurns: 3,
      using: &rng,
      excludedPromptIds: seenPromptIds,
      priorCategories: game2Categories
    )
    let game3Categories = Set(game3.blocks.map(\.category))
    #expect(game3Categories.count == 5)
    #expect(satOutGame2.isSubset(of: game3Categories))
    for prompt in game3.allStandardPrompts {
      #expect(seenPromptIds.insert(prompt.id).inserted)
    }

    // 45 100% unique standard prompts across Best-of-3, covering all 7 categories!
    #expect(seenPromptIds.count == 45)
    #expect(game1Categories.union(game2Categories).union(game3Categories).count == 7)
  }

  // MARK: - 6. Exact Payoff Symmetry & 5,000-Match v5 Monte Carlo Balance Simulation

  @Test("v5 stacked (+3) vs split-ticket (+2/+2) loadouts stay balanced across 5,000 matches")
  func v5StackedVsSplitTicketBalanceAndPacing() throws {
    // 1. Exact integer payoff symmetry check:
    // Stacked (+3 on 1 slice, +1 on 4 slices): sum of win values across 5 slices = 6 + 2 + 2 + 2 + 2 = 14 half-pts.
    // Split (+2 on 2 slices, +1 on 3 slices): sum of win values across 5 slices = 4 + 4 + 2 + 2 + 2 = 14 half-pts.
    let rules = RuleSet.v5Offline
    let stackedSum = Ideology.allCases.reduce(0) { sum, pick in
      sum + Scoring.halfPointsForWin(pick: pick, base: .radical, partyBase: .radical, rules: rules)
    }
    let splitSum = Ideology.allCases.reduce(0) { sum, pick in
      sum + Scoring.halfPointsForWin(pick: pick, base: .radical, partyBase: .liberal, rules: rules)
    }
    #expect(stackedSum == 14)
    #expect(splitSum == 14)

    // Exact zero-sum payoff matrix balance: sum of all 25 (p1Pick, p2Pick) net payoffs for
    // stacked vs split across all 5 relative rotations sums to exactly 0 (strictly fair).
    var grandNetSum = 0
    for rotation in 0..<5 {
      let p2Base = Ideology.radical.shifted(by: rotation)
      let p2Party = p2Base.shifted(by: 1)
      for p1Pick in Ideology.allCases {
        for p2Pick in Ideology.allCases {
          let score = Scoring.scoreTurn(
            p1Move: p1Pick,
            p2Move: p2Pick,
            p1Base: .radical,
            p2Base: p2Base,
            p1PartyBase: .radical,
            p2PartyBase: p2Party,
            rules: rules
          )
          grandNetSum += (score.p1HalfPoints - score.p2HalfPoints)
        }
      }
    }
    #expect(grandNetSum == 0)

    // 2. 5,000-match Monte Carlo simulation across randomized 7-category profiles:
    // P1 uses a stacked loadout (personal == party on every category)
    // P2 uses a split-ticket loadout (personal != party on every category)
    // Both play mixed Nash-weighted optimal strategy under v5Offline (First to 15 = 30 half-pts).
    var rng = SeededRandomNumberGenerator(seed: 2026_05)
    var stackedWins = 0
    var splitWins = 0
    var draws = 0
    var totalTurns = 0
    var koCount = 0
    let matchCount = 5_000
    let nonZeroShifts = [1, 2, 3, 4]

    for _ in 0..<matchCount {
      var p1Dict: [TopicCategory: Ideology] = [:]
      var p2Dict: [TopicCategory: Ideology] = [:]
      var p2PartyDict: [TopicCategory: Ideology] = [:]
      for category in TopicCategory.allCases {
        let p1Base = Ideology.allCases.randomElement(using: &rng) ?? .moderate
        let p2Base = Ideology.allCases.randomElement(using: &rng) ?? .moderate
        let shift = nonZeroShifts.randomElement(using: &rng) ?? 1
        p1Dict[category] = p1Base
        p2Dict[category] = p2Base
        p2PartyDict[category] = p2Base.shifted(by: shift)
      }
      let stackedPersonal = CategoryBaseProfile(bases: p1Dict)
      let stackedParty = stackedPersonal
      let splitPersonal = CategoryBaseProfile(bases: p2Dict)
      let splitParty = CategoryBaseProfile(bases: p2PartyDict)

      var state = MatchState.start(
        p1Bases: stackedPersonal,
        p2Bases: splitPersonal,
        rules: rules,
        using: &rng,
        p1PartyId: PoliticalPartyCatalog.grandMaverickCoalitionID,
        p2PartyId: PoliticalPartyCatalog.brassLedgerUnionID,
        p1PartyBases: stackedParty,
        p2PartyBases: splitParty
      )

      while let turn = state.currentTurnIndex {
        let upcoming = state.schedule.upcomingCategory(afterTurn: turn)
        let remaining = state.schedule.turnsRemainingInCurrentCategory(atTurn: turn)
        let m1 = ComputerOpponent.chooseMove(
          strategy: .optimal,
          myAnchor: state.p1Anchor,
          myBase: state.currentP1Base,
          opponentBase: state.currentP2Base,
          opponentAnchor: state.p2Anchor,
          nextCategoryBase: upcoming.map { stackedPersonal.base(for: $0.category) },
          turnsRemainingInCategory: remaining,
          enforceDialWindow: true,
          rules: rules,
          myPartyBase: state.currentP1PartyBase,
          opponentPartyBase: state.currentP2PartyBase,
          using: &rng
        )
        let m2 = ComputerOpponent.chooseMove(
          strategy: .optimal,
          myAnchor: state.p2Anchor,
          myBase: state.currentP2Base,
          opponentBase: state.currentP1Base,
          opponentAnchor: state.p1Anchor,
          nextCategoryBase: upcoming.map { splitPersonal.base(for: $0.category) },
          turnsRemainingInCategory: remaining,
          enforceDialWindow: true,
          rules: rules,
          myPartyBase: state.currentP2PartyBase,
          opponentPartyBase: state.currentP1PartyBase,
          using: &rng
        )
        state = try MatchReducer.reduce(
          state: state, event: .submitMove(seat: .playerOne, turnIndex: turn, ideology: m1)
        ).state
        state = try MatchReducer.reduce(
          state: state, event: .submitMove(seat: .playerTwo, turnIndex: turn, ideology: m2)
        ).state
      }

      totalTurns += state.history.count
      if state.history.count < rules.standardTurns {
        koCount += 1
      }
      switch state.phase {
      case .finished(.winner(.playerOne)): stackedWins += 1
      case .finished(.winner(.playerTwo)): splitWins += 1
      case .finished(.draw): draws += 1
      case .awaitingMoves: break
      }
    }

    let stackedRatePct = (stackedWins * 100) / matchCount
    let splitRatePct = (splitWins * 100) / matchCount
    let avgTurnsTenths = (totalTurns * 10) / matchCount
    print(
      "[v5 MonteCarlo 5000] stacked=\(stackedWins) (\(stackedRatePct)%), split=\(splitWins) (\(splitRatePct)%), draws=\(draws), KOs=\(koCount), avgTurns=\(avgTurnsTenths)/10"
    )

    // Both loadouts win meaningfully (balanced near 50/50) and pacing stays crisp
    #expect(stackedRatePct >= 40 && stackedRatePct <= 60)
    #expect(splitRatePct >= 40 && splitRatePct <= 60)
    #expect(avgTurnsTenths >= 90 && avgTurnsTenths <= 155)
  }

  // MARK: - 7. Audit Finding 1: v3/v4 Category Gating vs v5 All 7

  @Test("v3/v4 drawSchedule and MatchState.start never draw landAndIndustry or healthAndWelfare")
  func v4ScheduleNeverDrawsV5Categories() {
    #expect(TopicCategory.legacyFive.count == 5)
    #expect(TopicCategory.categories(forRulesVersion: 3) == TopicCategory.legacyFive)
    #expect(TopicCategory.categories(forRulesVersion: 4) == TopicCategory.legacyFive)
    #expect(TopicCategory.categories(forRulesVersion: 5) == TopicCategory.allCases)

    var rng = SeededRandomNumberGenerator(seed: 1924)
    let v5Only: Set<TopicCategory> = [.landAndIndustry, .healthAndWelfare]

    for _ in 0..<50 {
      let schedule = DebatePrompts.drawSchedule(rules: .v4Online, using: &rng)
      let drawnCategories = Set(schedule.blocks.map(\.category))
      #expect(drawnCategories.isDisjoint(with: v5Only))
      #expect(!v5Only.contains(schedule.suddenDeathCategory))

      let match = MatchState.start(
        p1Base: .radical,
        p2Base: .conservative,
        rules: .v4Online,
        using: &rng
      )
      let matchCategories = Set(match.schedule.blocks.map(\.category))
      #expect(matchCategories.isDisjoint(with: v5Only))
    }

    var v5Seen: Set<TopicCategory> = []
    for _ in 0..<30 {
      let v5Schedule = DebatePrompts.drawSchedule(rules: .v5Online, using: &rng)
      v5Seen.formUnion(v5Schedule.blocks.map(\.category))
    }
    #expect(v5Seen == Set(TopicCategory.allCases))
  }

  // MARK: - 8. Audit Finding 2: Pruned Bases Preserve Party & Platform + strictResolve

  @Test(
    "Pruned 5-category profile preserves explicit party & platform; strictResolve rejects invalid")
  func prunedBasesPreservePartyAndStrictResolve() {
    var rng = SeededRandomNumberGenerator(seed: 99)
    let schedule = DebatePrompts.drawSchedule(rules: .v5Online, using: &rng)

    // Brass Ledger player whose Taxes category was pruned to .moderate (defaultBase)
    let prunedLedgerBases = CategoryBaseProfile(
      bases: [
        .impossibleTransit: .conservative,
        .publicSpectacle: .conservative,
        .parlorBureaucracy: .conservative,
        .celestialCustoms: .conservative,
        .landAndIndustry: .conservative,
      ],
      defaultBase: .moderate
    )
    // Passing p1PartyId + explicit p1PartyBases (server/rebuilder path) MUST preserve Brass Ledger on pruned bases!
    let ledgerMatch = MatchState(
      p1Bases: prunedLedgerBases,
      p2Bases: .uniform(.radical),
      rules: .v5Online,
      schedule: schedule,
      p1PartyId: PoliticalPartyCatalog.brassLedgerUnionID,
      p2PartyId: PoliticalPartyCatalog.breadAndBarricadesID,
      p1PartyBases: PoliticalPartyCatalog.brassLedgerUnion.fixedPlatform,
      p2PartyBases: PoliticalPartyCatalog.breadAndBarricades.fixedPlatform
    )
    #expect(ledgerMatch.p1PartyId == PoliticalPartyCatalog.brassLedgerUnionID)
    #expect(ledgerMatch.p1PartyBases == PoliticalPartyCatalog.brassLedgerUnion.fixedPlatform)

    // Unqualified party passed WITHOUT pre-validated partyBases MUST NOT be granted!
    let rejectedMatch = MatchState(
      p1Bases: .uniform(.radical),
      p2Bases: .uniform(.radical),
      rules: .v5Online,
      schedule: schedule,
      p1PartyId: PoliticalPartyCatalog.ironMonocleOrderID,
      p2PartyId: PoliticalPartyCatalog.breadAndBarricadesID
    )
    #expect(rejectedMatch.p1PartyId != PoliticalPartyCatalog.ironMonocleOrderID)
    #expect(rejectedMatch.p1PartyId == PoliticalPartyCatalog.breadAndBarricadesID)

    // Maverick player with explicit p1PartyBases = .uniform(.radical) on pruned bases where overallAlignment would shift to .moderate
    let prunedMaverickBases = CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .radical,
        .impossibleTransit: .radical,
        .publicSpectacle: .conservative,
        .parlorBureaucracy: .conservative,
        .celestialCustoms: .moderate,
      ],
      defaultBase: .moderate
    )
    let explicitMaverickPlatform = CategoryBaseProfile.uniform(.radical)
    let maverickMatch = MatchState(
      p1Bases: prunedMaverickBases,
      p2Bases: .uniform(.liberal),
      rules: .v5Online,
      schedule: schedule,
      p1PartyId: PoliticalPartyCatalog.grandMaverickCoalitionID,
      p2PartyId: PoliticalPartyCatalog.civicLanternLeagueID,
      p1PartyBases: explicitMaverickPlatform
    )
    #expect(maverickMatch.p1PartyId == PoliticalPartyCatalog.grandMaverickCoalitionID)
    #expect(maverickMatch.p1PartyBases == explicitMaverickPlatform)

    // strictResolve returns nil for unknown or unqualified parties, never substituting Maverick
    #expect(
      PoliticalPartyCatalog.strictResolve(partyId: "nonexistent_party", for: .uniform(.radical))
        == nil)
    #expect(
      PoliticalPartyCatalog.strictResolve(
        partyId: PoliticalPartyCatalog.ironMonocleOrderID, for: .uniform(.radical)) == nil)
    #expect(
      PoliticalPartyCatalog.strictResolve(
        partyId: PoliticalPartyCatalog.breadAndBarricadesID, for: .uniform(.radical))
        == PoliticalPartyCatalog.breadAndBarricades)
  }

  // MARK: - 9. Audit Finding 3: DebateResponses Dual Alignment Voice & Codable Compat

  @Test("DebateResponses preview and reveal respect v5 DualStanceAlignment without false betrayal")
  func debateResponsesDualAlignment() throws {
    let prompt = try #require(DebatePrompts.all.first)

    // Personal base = .radical, party base = .moderate (distance 2, which would be .betrayal in v4!)
    let partyLinePreview = DebateResponses.previewResponse(
      prompt: prompt,
      selectedIdeology: .moderate,
      yourCategoryBase: .radical,
      yourOverallAlignment: .radical,
      opponentPublicCategoryBase: .liberal,
      lastRevealedTurn: nil,
      turnIndex: 0,
      yourPartyBase: .moderate,
      useDualPartyScoring: true
    )
    #expect(partyLinePreview.dualAlignment == .partyOnly)
    #expect(partyLinePreview.loyaltyTier != .betrayal)
    #expect(!partyLinePreview.line.contains("—"))

    let alignedBothPreview = DebateResponses.previewResponse(
      prompt: prompt,
      selectedIdeology: .radical,
      yourCategoryBase: .radical,
      yourOverallAlignment: .radical,
      opponentPublicCategoryBase: .liberal,
      lastRevealedTurn: nil,
      turnIndex: 0,
      yourPartyBase: .radical,
      useDualPartyScoring: true
    )
    #expect(alignedBothPreview.dualAlignment == .alignedBoth)
    #expect(alignedBothPreview.loyaltyTier == .trueBeliever)

    let crossedBothPreview = DebateResponses.previewResponse(
      prompt: prompt,
      selectedIdeology: .conservative,
      yourCategoryBase: .radical,
      yourOverallAlignment: .radical,
      opponentPublicCategoryBase: .liberal,
      lastRevealedTurn: nil,
      turnIndex: 0,
      yourPartyBase: .moderate,
      useDualPartyScoring: true
    )
    #expect(crossedBothPreview.dualAlignment == .crossedBoth)
    #expect(crossedBothPreview.loyaltyTier == .betrayal)

    // Reveal for a .partyOnly win (+2) MUST NOT use betrayal tier or betrayal prose
    let partyWinResolution = VisibleTurnResolution(
      turnIndex: 0,
      isSuddenDeath: false,
      category: prompt.category,
      prompt: prompt,
      yourBase: .radical,
      opponentBase: .conservative,
      yourPartyBase: .moderate,
      opponentPartyBase: .conservative,
      yourMove: .moderate,
      opponentMove: .conservative,
      yourAnchorAfter: .moderate,
      opponentAnchorAfter: .conservative,
      yourDeltaHalfPoints: 4,
      opponentDeltaHalfPoints: 0,
      yourTotalHalfPoints: 4,
      opponentTotalHalfPoints: 0
    )
    let reveal = DebateResponses.revealResponse(
      prompt: prompt,
      resolution: partyWinResolution,
      yourOverallAlignment: .radical,
      opponentOverallAlignment: .conservative,
      useDualPartyScoring: true
    )
    #expect(reveal.speaker == .you)
    #expect(reveal.dualAlignment == .partyOnly)
    #expect(reveal.loyaltyTier != .betrayal)
    #expect(!reveal.line.contains("sold out"))

    // Legacy CandidateRebuttal & RevealPunchline JSON without dualAlignment decode cleanly
    let legacyRebuttalJSON = """
      {"ideology":0,"loyaltyTier":"trueBeliever","line":"Test line"}
      """
    let decodedRebuttal = try JSONDecoder().decode(
      CandidateRebuttal.self, from: Data(legacyRebuttalJSON.utf8))
    #expect(decodedRebuttal.dualAlignment == nil)

    let legacyPunchlineJSON = """
      {"speaker":"you","loyaltyTier":"pivot","line":"Test reveal"}
      """
    let decodedPunchline = try JSONDecoder().decode(
      RevealPunchline.self, from: Data(legacyPunchlineJSON.utf8))
    #expect(decodedPunchline.dualAlignment == nil)
  }

  // MARK: - 10. Audit Finding 4: Best-of-3 Zero Repeats INCLUDING Sudden Death Across 50 Seeds

  @Test(
    "Best-of-3 series has 0 repeated prompts INCLUDING 3 sudden-death turns per game across 50 seeds"
  )
  func bestOf3ZeroRepeatsWithSuddenDeath() {
    for seed: UInt64 in 1...50 {
      var rng = SeededRandomNumberGenerator(seed: seed * 997)
      var usedIds: Set<String> = []
      var priorCategories: Set<TopicCategory> = []

      for game in 1...3 {
        let schedule = DebatePrompts.drawSchedule(
          rules: .v5Online,
          using: &rng,
          excludedPromptIds: usedIds,
          priorCategories: priorCategories
        )
        #expect(schedule.allStandardPrompts.count == 15)
        #expect(schedule.suddenDeathPrompts.count == 3)

        let gamePrompts = schedule.allStandardPrompts + schedule.suddenDeathPrompts
        for prompt in gamePrompts {
          #expect(
            usedIds.insert(prompt.id).inserted,
            "Repeated prompt \(prompt.id) in game \(game) on seed \(seed)"
          )
        }
        priorCategories = Set(schedule.blocks.map(\.category))
      }
      #expect(usedIds.count == 54)
    }
  }

  // MARK: - 11. Audit Finding 5: RematchSeriesState Tracks lastGameCategories & Codable Compat

  @Test("RematchSeriesState.advancing stores lastGameCategories and decodes legacy JSON")
  func rematchSeriesTracksLastGameCategories() throws {
    let start = RematchSeriesState.start(seriesId: "s-1")
    #expect(start.lastGameCategories.isEmpty)

    let playedCats: [TopicCategory] = [
      .monetarySurrealism, .impossibleTransit, .publicSpectacle, .parlorBureaucracy,
      .celestialCustoms,
    ]
    let game2 = try #require(
      start.advancing(
        after: .winner(.playerOne),
        endReason: .completed,
        playedPromptIds: ["p1", "p2"],
        playedCategories: playedCats
      )
    )
    #expect(game2.lastGameCategories == playedCats)

    let encoded = try JSONEncoder().encode(game2)
    let roundTripped = try JSONDecoder().decode(RematchSeriesState.self, from: encoded)
    #expect(roundTripped == game2)

    let legacyJSON = """
      {"seriesId":"s-legacy","gameNumber":2,"p1Wins":1,"p2Wins":0,"draws":0,"usedPromptIds":["p1"]}
      """
    let decodedLegacy = try JSONDecoder().decode(
      RematchSeriesState.self, from: Data(legacyJSON.utf8))
    #expect(decodedLegacy.lastGameCategories.isEmpty)
  }

  // MARK: - 12. Audit Finding 6: RuleSet v5 Consistency

  @Test("RuleSet v5 always enables useDualPartyScoring unless explicitly overridden")
  func ruleSetV5Consistency() throws {
    #expect(RuleSet().version == 3)
    #expect(RuleSet().useDualPartyScoring == false)
    #expect(RuleSet(version: 5).useDualPartyScoring == true)

    let v5MissingFlagJSON = """
      {
        "version": 5,
        "categoriesPerMatch": 5,
        "questionsPerCategory": 3,
        "standardTurns": 15,
        "maxSuddenDeathTurns": 3,
        "baseWinHalfPoints": 4,
        "adjacentWinHalfPoints": 2,
        "farWinHalfPoints": 1,
        "missedTurnOpponentHalfPoints": 2,
        "samePickHalfPoints": 0,
        "enforceDialWindow": true
      }
      """
    let decodedV5 = try JSONDecoder().decode(RuleSet.self, from: Data(v5MissingFlagJSON.utf8))
    #expect(decodedV5.version == 5)
    #expect(decodedV5.useDualPartyScoring == true)
  }

  // MARK: - 13. Audit Finding 7: Party-Aware Optimal & Strategist Entropy under v5

  @Test("Party-aware optimal responds to party bases and strategist keeps mixed entropy in v5")
  func computerOpponentV5Tuning() {
    // Party-aware optimal weights MUST differ when party base changes from stacked to split!
    let stackedWeights = ComputerOpponent.optimalDualWeights(
      myBase: .radical,
      opponentBase: .liberal,
      myPartyBase: .radical,
      opponentPartyBase: .liberal,
      rules: .v5Offline
    )
    let splitWeights = ComputerOpponent.optimalDualWeights(
      myBase: .radical,
      opponentBase: .liberal,
      myPartyBase: .conservative,
      opponentPartyBase: .reactionary,
      rules: .v5Offline
    )
    #expect(stackedWeights != splitWeights)

    // Worst-case exploitability check across all 125 (myBase, oppBase, myPartyBase) combinations!
    // Alternating 64-round CFR+ must keep exploitability well below 0.25 half-points/turn.
    var worstLeakBps = 0
    for myBase in Ideology.allCases {
      for oppBase in Ideology.allCases {
        for myParty in Ideology.allCases {
          let oppParty = oppBase
          let weights = ComputerOpponent.optimalDualWeights(
            myBase: myBase,
            opponentBase: oppBase,
            myPartyBase: myParty,
            opponentPartyBase: oppParty,
            rules: .v5Offline
          )
          let oppWeights = ComputerOpponent.optimalDualWeights(
            myBase: oppBase,
            opponentBase: myBase,
            myPartyBase: oppParty,
            opponentPartyBase: myParty,
            rules: .v5Offline
          )
          let wSum = max(1, weights.reduce(0, +))
          let owSum = max(1, oppWeights.reduce(0, +))

          // Value of p1's strategy against opponent's best response (scaled x1000)
          var worstAgainstBR = Int.max
          for oppMove in Ideology.allCases {
            var ev = 0
            for myMove in Ideology.allCases {
              let s = Scoring.scoreTurn(
                p1Move: myMove, p2Move: oppMove,
                p1Base: myBase, p2Base: oppBase,
                p1PartyBase: myParty, p2PartyBase: oppParty,
                rules: .v5Offline
              )
              ev += weights[myMove.rawValue] * (s.p1HalfPoints - s.p2HalfPoints)
            }
            worstAgainstBR = min(worstAgainstBR, (ev * 1_000) / wSum)
          }

          // Value of p1's best response against opponent's strategy (upper bound on game value)
          var bestResponseVal = Int.min
          for myMove in Ideology.allCases {
            var ev = 0
            for oppMove in Ideology.allCases {
              let s = Scoring.scoreTurn(
                p1Move: myMove, p2Move: oppMove,
                p1Base: myBase, p2Base: oppBase,
                p1PartyBase: myParty, p2PartyBase: oppParty,
                rules: .v5Offline
              )
              ev += oppWeights[oppMove.rawValue] * (s.p1HalfPoints - s.p2HalfPoints)
            }
            bestResponseVal = max(bestResponseVal, (ev * 1_000) / owSum)
          }
          let dualGap = max(0, bestResponseVal - worstAgainstBR)
          worstLeakBps = max(worstLeakBps, dualGap)
        }
      }
    }
    // Dual exploitability sum (p1 leak + p2 leak) stays under 0.25 half-points (250 milli-half-pts)!
    #expect(worstLeakBps <= 250)

    // Party-aware .optimal beats naive .random decisively in v5 matches
    var rng = SeededRandomNumberGenerator(seed: 777)
    var optimalScore = 0
    var randomScore = 0
    for _ in 0..<200 {
      let m1 = ComputerOpponent.chooseMove(
        strategy: .optimal,
        myAnchor: .radical,
        myBase: .radical,
        opponentBase: .moderate,
        opponentAnchor: .moderate,
        enforceDialWindow: false,
        rules: .v5Offline,
        myPartyBase: .radical,
        opponentPartyBase: .conservative,
        using: &rng
      )
      let m2 = ComputerOpponent.chooseMove(
        strategy: .random,
        myAnchor: .moderate,
        myBase: .moderate,
        opponentBase: .radical,
        opponentAnchor: .radical,
        enforceDialWindow: false,
        rules: .v5Offline,
        myPartyBase: .conservative,
        opponentPartyBase: .radical,
        using: &rng
      )
      let score = Scoring.scoreTurn(
        p1Move: m1,
        p2Move: m2,
        p1Base: .radical,
        p2Base: .moderate,
        p1PartyBase: .radical,
        p2PartyBase: .conservative,
        rules: .v5Offline
      )
      optimalScore += score.p1HalfPoints
      randomScore += score.p2HalfPoints
    }
    #expect(optimalScore > randomScore)

    // Strategist maintains mixed play across 3-option dial windows in v5 (not collapsing to 1 move)
    var multiChoiceStates = 0
    var totalStates = 0
    for myBase in Ideology.allCases {
      for oppBase in Ideology.allCases {
        for myAnchor in Ideology.allCases {
          totalStates += 1
          var observed: Set<Ideology> = []
          for _ in 0..<40 {
            let pick = ComputerOpponent.chooseMove(
              strategy: .strategist,
              myAnchor: myAnchor,
              myBase: myBase,
              opponentBase: oppBase,
              opponentAnchor: oppBase,
              enforceDialWindow: true,
              rules: .v5Offline,
              myPartyBase: myBase.shifted(by: 1),
              opponentPartyBase: oppBase,
              using: &rng
            )
            observed.insert(pick)
          }
          if observed.count >= 2 {
            multiChoiceStates += 1
          }
        }
      }
    }
    let mixedPct = (multiChoiceStates * 100) / totalStates
    #expect(mixedPct >= 60, "Strategist v5 mixed rate too low: \(mixedPct)%")
  }

  // MARK: - 14. Audit Finding 8: PlayerStats v5 Expected Half-Points Calibration

  @Test("PlayerStats calibrates expected half-points for v5 and decodes legacy telemetry")
  func playerStatsV5Calibration() throws {
    var rng = SeededRandomNumberGenerator(seed: 2026_08)
    var matches: [CompletedHumanMatchRecord] = []

    // Simulate 150 completed v5 matches (2,250 turns) between two party-aware .optimal players
    for _ in 0..<150 {
      var turns: [MatchTurnTelemetry] = []
      var yourTotal = 0
      var oppTotal = 0
      for _ in 0..<15 {
        let m1 = ComputerOpponent.chooseMove(
          strategy: .optimal,
          myAnchor: .radical,
          myBase: .radical,
          opponentBase: .moderate,
          opponentAnchor: .moderate,
          enforceDialWindow: false,
          rules: .v5Offline,
          myPartyBase: .radical,
          opponentPartyBase: .conservative,
          using: &rng
        )
        let m2 = ComputerOpponent.chooseMove(
          strategy: .optimal,
          myAnchor: .moderate,
          myBase: .moderate,
          opponentBase: .radical,
          opponentAnchor: .radical,
          enforceDialWindow: false,
          rules: .v5Offline,
          myPartyBase: .conservative,
          opponentPartyBase: .radical,
          using: &rng
        )
        let score = Scoring.scoreTurn(
          p1Move: m1,
          p2Move: m2,
          p1Base: .radical,
          p2Base: .moderate,
          p1PartyBase: .radical,
          p2PartyBase: .conservative,
          rules: .v5Offline
        )
        yourTotal += score.p1HalfPoints
        oppTotal += score.p2HalfPoints
        turns.append(
          MatchTurnTelemetry(
            category: .monetarySurrealism,
            yourBase: .radical,
            opponentBase: .moderate,
            yourPartyBase: .radical,
            opponentPartyBase: .conservative,
            useDualPartyScoring: true,
            yourMove: m1,
            opponentMove: m2,
            yourAnchorBefore: .radical,
            yourDeltaHalfPoints: score.p1HalfPoints,
            opponentDeltaHalfPoints: score.p2HalfPoints
          )
        )
      }
      let outcome: VisibleMatchOutcome =
        yourTotal > oppTotal ? .youWon : (oppTotal > yourTotal ? .opponentWon : .draw)
      matches.append(
        CompletedHumanMatchRecord(
          outcome: outcome,
          endReason: .completed,
          yourTotalHalfPoints: yourTotal,
          opponentTotalHalfPoints: oppTotal,
          turns: turns
        )
      )
    }

    let summary = PlayerStatsAggregator.buildSummary(from: matches)
    // Under v4 expectations (~0.75-1.0 hp/turn), 600 v5 turns would be inflated by +150 to +250 hp!
    // With v5 calibration, actual vs expected stays tightly centered (within +/- 12% of actual).
    let diff = abs(summary.halfPointsAboveExpected)
    #expect(
      diff * 100 <= summary.expectedHalfPointsScored * 12,
      "v5 expected calibration drifted: actual=\(summary.actualHalfPointsScored), expected=\(summary.expectedHalfPointsScored)"
    )

    // Legacy MatchTurnTelemetry JSON without party keys decodes cleanly with useDualPartyScoring == false
    let legacyTelemetryJSON = """
      {
        "category": "monetarySurrealism",
        "yourBase": 0,
        "opponentBase": 2,
        "yourMove": 0,
        "opponentMove": 1,
        "yourAnchorBefore": 0,
        "yourDeltaHalfPoints": 4,
        "opponentDeltaHalfPoints": 0
      }
      """
    let decoded = try JSONDecoder().decode(
      MatchTurnTelemetry.self, from: Data(legacyTelemetryJSON.utf8))
    #expect(decoded.yourPartyBase == nil)
    #expect(decoded.opponentPartyBase == nil)
    #expect(decoded.useDualPartyScoring == false)
  }

  // MARK: - 15. Audit Test Gaps: Exact Boundary & Single-Pillar Tests for All 8 Parties

  @Test("All 8 political parties enforce exact compass boundaries and single-pillar requirements")
  func allEightPartiesExactBoundaryAndPillarTests() {
    // Civic Lantern League: compass 5...13 AND >= 4 rad/lib
    let lanternAt13 = CategoryBaseProfile(bases: [
      .monetarySurrealism: .liberal, .impossibleTransit: .liberal,
      .publicSpectacle: .liberal, .parlorBureaucracy: .liberal,
      .celestialCustoms: .conservative, .landAndIndustry: .conservative,
      .healthAndWelfare: .conservative,
    ])
    #expect(PoliticalPartyCatalog.compassTotal(for: lanternAt13) == 13)
    #expect(PoliticalPartyCatalog.civicLanternLeague.isQualified(by: lanternAt13))

    let lanternAt14 = CategoryBaseProfile(bases: [
      .monetarySurrealism: .liberal, .impossibleTransit: .liberal,
      .publicSpectacle: .liberal, .parlorBureaucracy: .liberal,
      .celestialCustoms: .conservative, .landAndIndustry: .conservative,
      .healthAndWelfare: .reactionary,
    ])
    #expect(PoliticalPartyCatalog.compassTotal(for: lanternAt14) == 14)
    #expect(!PoliticalPartyCatalog.civicLanternLeague.isQualified(by: lanternAt14))

    let lanternOnly3Prog = CategoryBaseProfile(bases: [
      .monetarySurrealism: .radical, .impossibleTransit: .radical,
      .publicSpectacle: .radical, .parlorBureaucracy: .moderate,
      .celestialCustoms: .moderate, .landAndIndustry: .moderate,
      .healthAndWelfare: .moderate,
    ])
    #expect(PoliticalPartyCatalog.compassTotal(for: lanternOnly3Prog) == 8)
    #expect(!PoliticalPartyCatalog.civicLanternLeague.isQualified(by: lanternOnly3Prog))

    // Velvet Technocrat Caucus: compass 10...18 AND (>= 2 moderate OR >= 5 near-moderate)
    let techFailHighCompass = CategoryBaseProfile(bases: [
      .monetarySurrealism: .moderate, .impossibleTransit: .moderate,
      .publicSpectacle: .conservative, .parlorBureaucracy: .conservative,
      .celestialCustoms: .conservative, .landAndIndustry: .conservative,
      .healthAndWelfare: .conservative,
    ])
    #expect(PoliticalPartyCatalog.compassTotal(for: techFailHighCompass) == 19)
    #expect(!PoliticalPartyCatalog.velvetTechnocratCaucus.isQualified(by: techFailHighCompass))

    let techFailNoCenter = CategoryBaseProfile(bases: [
      .monetarySurrealism: .radical, .impossibleTransit: .radical,
      .publicSpectacle: .radical, .parlorBureaucracy: .moderate,
      .celestialCustoms: .reactionary, .landAndIndustry: .reactionary,
      .healthAndWelfare: .reactionary,
    ])
    #expect(PoliticalPartyCatalog.compassTotal(for: techFailNoCenter) == 14)
    #expect(!PoliticalPartyCatalog.velvetTechnocratCaucus.isQualified(by: techFailNoCenter))

    // Brass Ledger Union: compass 15...23 AND Taxes right AND (Power right || Industry right)
    let ledgerFailTaxes = CategoryBaseProfile(bases: [
      .monetarySurrealism: .moderate, .impossibleTransit: .conservative,
      .publicSpectacle: .conservative, .parlorBureaucracy: .conservative,
      .celestialCustoms: .conservative, .landAndIndustry: .conservative,
      .healthAndWelfare: .conservative,
    ])
    #expect(PoliticalPartyCatalog.compassTotal(for: ledgerFailTaxes) == 20)
    #expect(!PoliticalPartyCatalog.brassLedgerUnion.isQualified(by: ledgerFailTaxes))

    let ledgerFailInstRight = CategoryBaseProfile(bases: [
      .monetarySurrealism: .conservative, .impossibleTransit: .conservative,
      .publicSpectacle: .conservative, .parlorBureaucracy: .moderate,
      .celestialCustoms: .reactionary, .landAndIndustry: .moderate,
      .healthAndWelfare: .conservative,
    ])
    #expect(PoliticalPartyCatalog.compassTotal(for: ledgerFailInstRight) == 20)
    #expect(!PoliticalPartyCatalog.brassLedgerUnion.isQualified(by: ledgerFailInstRight))

    // Iron Monocle Order: compass >= 20 AND Reactionary on Borders || Power || Speech
    let monocleFailNoReaPillar = CategoryBaseProfile(bases: [
      .monetarySurrealism: .reactionary, .impossibleTransit: .reactionary,
      .publicSpectacle: .conservative, .parlorBureaucracy: .conservative,
      .celestialCustoms: .conservative, .landAndIndustry: .reactionary,
      .healthAndWelfare: .reactionary,
    ])
    #expect(PoliticalPartyCatalog.compassTotal(for: monocleFailNoReaPillar) == 25)
    #expect(!PoliticalPartyCatalog.ironMonocleOrder.isQualified(by: monocleFailNoReaPillar))

    let monocleAt19 = CategoryBaseProfile(bases: [
      .monetarySurrealism: .moderate, .impossibleTransit: .moderate,
      .publicSpectacle: .moderate, .parlorBureaucracy: .conservative,
      .celestialCustoms: .reactionary, .landAndIndustry: .conservative,
      .healthAndWelfare: .conservative,
    ])
    #expect(PoliticalPartyCatalog.compassTotal(for: monocleAt19) == 19)
    #expect(!PoliticalPartyCatalog.ironMonocleOrder.isQualified(by: monocleAt19))

    // Wildcard Libertine Front: dropping to 1 civil left fails
    let libertineFail = CategoryBaseProfile(bases: [
      .monetarySurrealism: .conservative, .impossibleTransit: .conservative,
      .publicSpectacle: .radical, .parlorBureaucracy: .moderate,
      .celestialCustoms: .moderate, .landAndIndustry: .conservative,
      .healthAndWelfare: .conservative,
    ])
    #expect(!PoliticalPartyCatalog.wildcardLibertineFront.isQualified(by: libertineFail))

    // Fortress Guild Populists: dropping to 1 order right fails
    let fortressFail = CategoryBaseProfile(bases: [
      .monetarySurrealism: .radical, .impossibleTransit: .liberal,
      .publicSpectacle: .moderate, .parlorBureaucracy: .moderate,
      .celestialCustoms: .reactionary, .landAndIndustry: .moderate,
      .healthAndWelfare: .liberal,
    ])
    #expect(!PoliticalPartyCatalog.fortressGuildPopulists.isQualified(by: fortressFail))
  }

  // MARK: - 16. Audit Test Gaps: Player 1 & Player 2 Visibility, 15-Turn + SD + Codable Round-Trip

  @Test(
    "Both seats see mirrored party fields, v5 runs 15 turns + sudden death, and Codable round-trips"
  )
  func playerTwoVisibilityFullV5MatchSuddenDeathAndCodable() throws {
    var rng = SeededRandomNumberGenerator(seed: 1920)
    let rules = RuleSet(
      version: 5,
      categoriesPerMatch: 5,
      questionsPerCategory: 3,
      standardTurns: 15,
      maxSuddenDeathTurns: 3,
      enforceDialWindow: false,
      targetHalfPoints: 30,
      autoPickOnTimeout: true,
      fastForwardAutoPickThreshold: 2,
      useDualPartyScoring: true
    )

    var state = MatchState.start(
      p1Bases: .uniform(.radical),
      p2Bases: .uniform(.conservative),
      rules: rules,
      using: &rng,
      p1PartyId: PoliticalPartyCatalog.breadAndBarricadesID,
      p2PartyId: PoliticalPartyCatalog.brassLedgerUnionID
    )

    let v1 = state.visibleState(for: .playerOne)
    let v2 = state.visibleState(for: .playerTwo)
    #expect(v1.myPartyId == PoliticalPartyCatalog.breadAndBarricadesID)
    #expect(v1.opponentPartyId == PoliticalPartyCatalog.brassLedgerUnionID)
    #expect(v2.myPartyId == PoliticalPartyCatalog.brassLedgerUnionID)
    #expect(v2.opponentPartyId == PoliticalPartyCatalog.breadAndBarricadesID)
    #expect(v1.myPartyBase == v2.opponentPartyBase)
    #expect(v1.opponentPartyBase == v2.myPartyBase)
    #expect(v1.myPartyBases == v2.opponentPartyBases)
    #expect(v1.opponentPartyBases == v2.myPartyBases)

    // Play 15 tied turns so the v5 match enters sudden death at 0-0
    for turn in 0..<15 {
      state = try MatchReducer.reduce(
        state: state, event: .submitMove(seat: .playerOne, turnIndex: turn, ideology: .moderate)
      ).state
      state = try MatchReducer.reduce(
        state: state, event: .submitMove(seat: .playerTwo, turnIndex: turn, ideology: .moderate)
      ).state
    }
    #expect(state.phase == .awaitingMoves(turnIndex: 15, isSuddenDeath: true))

    // v5 MatchState Codable round-trip mid-sudden-death
    let encodedState = try JSONEncoder().encode(state)
    let decodedState = try JSONDecoder().decode(MatchState.self, from: encodedState)
    #expect(decodedState == state)

    // Resolve sudden death turn 15 with a P2 win
    state = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerOne, turnIndex: 15, ideology: .reactionary)
    ).state
    let (finished, sdRes) = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerTwo, turnIndex: 15, ideology: .conservative)
    )
    #expect(sdRes?.isSuddenDeath == true)
    #expect(sdRes?.p2DeltaHalfPoints ?? 0 > 0)
    #expect(finished.phase == .finished(.winner(.playerTwo)))
    #expect(finished.endReason == .completed)

    // Legacy TurnResolution JSON without party keys decodes cleanly
    let legacyTurnJSON = """
      {
        "turnIndex": 0,
        "isSuddenDeath": false,
        "category": "monetarySurrealism",
        "p1Base": 0,
        "p2Base": 1,
        "p1Move": 0,
        "p2Move": 1,
        "p1AnchorAfter": 0,
        "p2AnchorAfter": 1,
        "p1DeltaHalfPoints": 4,
        "p2DeltaHalfPoints": 0,
        "p1TotalHalfPoints": 4,
        "p2TotalHalfPoints": 0
      }
      """
    let decodedTurn = try JSONDecoder().decode(
      TurnResolution.self, from: Data(legacyTurnJSON.utf8))
    #expect(decodedTurn.p1PartyBase == nil)
    #expect(decodedTurn.p2PartyBase == nil)

    // Legacy v4 MatchState JSON without party keys decodes cleanly
    let legacyMatch = MatchState(p1Base: .radical, p2Base: .liberal, rules: .v4Online)
    let matchData = try JSONEncoder().encode(legacyMatch)
    let rawDict = try #require(
      JSONSerialization.jsonObject(with: matchData) as? [String: Any]
    )
    var strippedDict = rawDict
    strippedDict.removeValue(forKey: "p1PartyId")
    strippedDict.removeValue(forKey: "p2PartyId")
    strippedDict.removeValue(forKey: "p1PartyBases")
    strippedDict.removeValue(forKey: "p2PartyBases")
    let strippedData = try JSONSerialization.data(withJSONObject: strippedDict)
    let decodedLegacyMatch = try JSONDecoder().decode(MatchState.self, from: strippedData)
    #expect(decodedLegacyMatch.p1PartyId == nil)
    #expect(decodedLegacyMatch.p2PartyId == nil)
    #expect(decodedLegacyMatch.p1PartyBases == nil)
    #expect(decodedLegacyMatch.p2PartyBases == nil)
  }

  @Test("RatingSystem.choosePublicComputerMove forwards v5 party bases into ComputerOpponent")
  func choosePublicComputerMoveForwardsPartyBases() {
    var scheduleRng = SeededRandomNumberGenerator(seed: 1929)
    let p1Bases = CategoryBaseProfile.uniform(.moderate)
    let p2Bases = CategoryBaseProfile.uniform(.liberal)
    let p1Party = PoliticalPartyCatalog.velvetTechnocratCaucus
    let p2Party = PoliticalPartyCatalog.breadAndBarricades
    let state = MatchState.start(
      p1Bases: p1Bases,
      p2Bases: p2Bases,
      rules: .v5Online,
      using: &scheduleRng,
      p1PartyId: p1Party.id,
      p2PartyId: p2Party.id,
      p1PartyBases: p1Party.platformProfile(for: p1Bases),
      p2PartyBases: p2Party.platformProfile(for: p2Bases)
    )
    let visible = state.visibleState(for: .playerTwo)
    #expect(visible.myPartyBase != nil)
    #expect(visible.opponentPartyBase != nil)

    for difficulty in ComputerMatchDifficulty.allCases {
      var rngPublic = SeededRandomNumberGenerator(seed: 4242)
      let publicPick = RatingSystem.choosePublicComputerMove(
        difficulty: difficulty,
        visibleState: visible,
        rules: .v5Online,
        using: &rngPublic
      )

      let upcoming = visible.schedule.upcomingCategory(afterTurn: 0)
      let nextBase = upcoming.map { visible.myBases.base(for: $0.category) }
      let turnsRemaining = visible.schedule.turnsRemainingInCurrentCategory(atTurn: 0)
      var rngDirect = SeededRandomNumberGenerator(seed: 4242)
      let directPick = ComputerOpponent.chooseMove(
        strategy: difficulty.strategy,
        myAnchor: visible.myAnchor,
        myBase: visible.myBase,
        opponentBase: visible.opponentBase,
        opponentAnchor: visible.opponentAnchor,
        nextCategoryBase: nextBase,
        turnsRemainingInCategory: turnsRemaining,
        enforceDialWindow: RuleSet.v5Online.enforceDialWindow,
        rules: .v5Online,
        myPartyBase: visible.myPartyBase,
        opponentPartyBase: visible.opponentPartyBase,
        using: &rngDirect
      )
      #expect(publicPick == directPick)
    }
  }

  @Test(
    "Sitting-out categories with >= 3 unseen prompts still rotate into Game 3 after a fast Game 2 knockout"
  )
  func sittingOutCategoriesRotateInAfterFastKnockout() {
    let all = TopicCategory.allCases
    let c1 = all[0]
    let c2 = all[1]
    let c3 = all[2]
    let c4 = all[3]
    let c5 = all[4]
    let s1 = all[5]
    let s2 = all[6]

    // Simulate Game 1 ending on turn 8: c1 used 3 prompts (6 unseen), c2 used 3 (6 unseen), c3 used 2 (7 unseen).
    // Game 2 scheduled [c3, s1, s2, c4, c5] ({c1, c2} sat out Game 2 with 6 unseen each) and ended on turn 5:
    // c3 used 3 more (4 unseen), s1 used 2 (7 unseen), while s2/c4/c5 still have 9 unseen each.
    let c1Prompts = DebatePrompts.prompts(for: c1).prefix(3).map(\.id)
    let c2Prompts = DebatePrompts.prompts(for: c2).prefix(3).map(\.id)
    let c3Prompts = DebatePrompts.prompts(for: c3).prefix(5).map(\.id)
    let s1Prompts = DebatePrompts.prompts(for: s1).prefix(2).map(\.id)
    let excluded = Set(c1Prompts + c2Prompts + c3Prompts + s1Prompts)

    let game2Categories: Set<TopicCategory> = [c3, s1, s2, c4, c5]
    for seed in UInt64(1)...UInt64(25) {
      var rng = SeededRandomNumberGenerator(seed: seed)
      let game3 = DebatePrompts.drawSchedule(
        rules: .v5Online,
        using: &rng,
        excludedPromptIds: excluded,
        priorCategories: game2Categories
      )
      let game3Categories = Set(game3.blocks.map(\.category))
      #expect(game3Categories.count == 5)
      // Both sitting-out categories from Game 2 have 6 unseen prompts (>= 3) so both MUST rotate into Game 3.
      #expect(game3Categories.contains(c1))
      #expect(game3Categories.contains(c2))
      // Zero repeated prompts across all 3 games.
      let game3Prompts = Set(game3.allStandardPrompts.map(\.id))
      #expect(game3Prompts.isDisjoint(with: excluded))
    }
  }
}
