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
    #expect(nonMonotonicCount >= 18, "Almost all blind quiz questions must be non-monotonic")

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
}
