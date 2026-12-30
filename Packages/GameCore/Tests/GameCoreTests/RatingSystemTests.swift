import Foundation
import GameCore
import Testing

@Suite("RatingSystem — §4.5 Invariants, Handicap Math, Monte Carlo & Active-Winner Ladder")
struct RatingSystemTests {
  // MARK: - Handoff §4.5 Computer-Stakes Invariants (All 5)

  @Test(
    "§4.5 Invariant 1: every rated human win > largest computer win and every rated human loss > largest computer loss across all gaps, matchups, counts, stakes, and end reasons"
  )
  func invariant1HumanAlwaysExceedsComputerStakes() {
    let maxComputerWin = ComputerMatchDifficulty.allCases.map(\.winDelta).max() ?? 0
    let maxComputerLossMagnitude =
      ComputerMatchDifficulty.allCases.map { abs($0.lossDelta) }.max() ?? 0

    #expect(maxComputerWin == 6)
    #expect(maxComputerLossMagnitude == 6)

    let ratings = [500, 1_200, 2_200]
    let matchCounts = [0, 4, 5, 10, 25, 50]
    let endReasons: [MatchEndReason] = [.completed, .forfeitQuit, .forfeitMissedTurns]

    for r1 in ratings {
      for r2 in ratings {
        for base2 in Ideology.allCases {
          for count in matchCounts {
            for multiplier in [1, 2, 3] {
              for reason in endReasons {
                let p1 = RatingPlayerSnapshot(
                  rating: r1,
                  completedHumanMatches: count,
                  seasonHumanMatches: count,
                  seasonHumanWins: count,
                  seasonComputerNetGain: 0
                )
                let p2 = RatingPlayerSnapshot(
                  rating: r2,
                  completedHumanMatches: count,
                  seasonHumanMatches: count,
                  seasonHumanWins: 0,
                  seasonComputerNetGain: 0
                )
                let result = RatingSystem.resolveHumanMatch(
                  p1: p1,
                  p2: p2,
                  outcome: .winner(.playerOne),
                  endReason: reason,
                  p1HalfPoints: 24,
                  p2HalfPoints: 22,
                  p1Bases: .uniform(.radical),
                  p2Bases: .uniform(base2),
                  categories: TopicCategory.allCases,
                  stakesMultiplier: multiplier,
                  priorRatedSeriesWithOpponentLast24h: 0
                )
                #expect(result.playerOne.delta > maxComputerWin)
                #expect(abs(result.playerTwo.delta) > maxComputerLossMagnitude)
              }
            }
          }
        }
      }
    }
  }

  @Test(
    "§4.5 Invariant 2: +30/season computer net gain cap locks further wins AND losses to 0/0 without floor-clamp exploit"
  )
  func invariant2ComputerSeasonCapAndFloorSafety() {
    // At +28 net gain, Hard win (+6) clamps to +2 to reach exactly +30.
    let nearCap = RatingPlayerSnapshot(rating: 1_250, seasonComputerNetGain: 28)
    let cappedWin = RatingSystem.resolveComputerMatch(
      human: nearCap,
      difficulty: .hard,
      isQueueFallback: true,
      outcome: .youWon,
      endReason: .completed
    )
    #expect(cappedWin.change.delta == 2)
    #expect(cappedWin.change.after == 1_252)
    #expect(cappedWin.seasonComputerNetGainAfter == 30)

    // Once at cap (+30 or above), both wins AND losses change nothing (0/0).
    for net in [30, 31] {
      let atCap = RatingPlayerSnapshot(rating: 1_252, seasonComputerNetGain: net)
      for difficulty in ComputerMatchDifficulty.allCases {
        let winAfterCap = RatingSystem.resolveComputerMatch(
          human: atCap,
          difficulty: difficulty,
          isQueueFallback: true,
          outcome: .youWon,
          endReason: .completed
        )
        #expect(winAfterCap.change.delta == 0)
        #expect(winAfterCap.seasonComputerNetGainAfter == net)

        let lossAfterCap = RatingSystem.resolveComputerMatch(
          human: atCap,
          difficulty: difficulty,
          isQueueFallback: true,
          outcome: .opponentWon,
          endReason: .completed
        )
        #expect(lossAfterCap.change.delta == 0)
        #expect(lossAfterCap.seasonComputerNetGainAfter == net)
      }
    }

    // Floor-clamp safety: a player at rating 2 losing to Hard (-6) drops by only -2 to rating 0.
    // Net gain must decrease by -2 (actual applied delta), NOT -6 (phantom headroom).
    let nearFloor = RatingPlayerSnapshot(rating: 2, seasonComputerNetGain: 10)
    let flooredLoss = RatingSystem.resolveComputerMatch(
      human: nearFloor,
      difficulty: .hard,
      isQueueFallback: true,
      outcome: .opponentWon,
      endReason: .completed
    )
    #expect(flooredLoss.change.after == 0)
    #expect(flooredLoss.change.delta == -2)
    #expect(flooredLoss.seasonComputerNetGainAfter == 8)

    // Negative corrupted rating must NOT manufacture positive appliedDelta on a draw.
    let negativeCorrupted = RatingPlayerSnapshot(rating: -5, seasonComputerNetGain: 10)
    let drawOnCorrupted = RatingSystem.resolveComputerMatch(
      human: negativeCorrupted,
      difficulty: .medium,
      isQueueFallback: true,
      outcome: .draw,
      endReason: .completed
    )
    #expect(drawOnCorrupted.change.before == 0)
    #expect(drawOnCorrupted.change.after == 0)
    #expect(drawOnCorrupted.seasonComputerNetGainAfter == 10)
  }

  @Test("§4.5 Invariant 3: practice computer matches (isQueueFallback == false) are never rated")
  func invariant3PracticeNeverRated() {
    let player = RatingPlayerSnapshot(rating: 1_200, seasonComputerNetGain: 0)
    for difficulty in ComputerMatchDifficulty.allCases {
      for outcome in [VisibleMatchOutcome.youWon, .opponentWon, .draw] {
        let result = RatingSystem.resolveComputerMatch(
          human: player,
          difficulty: difficulty,
          isQueueFallback: false,
          outcome: outcome,
          endReason: .completed
        )
        #expect(result.change.delta == 0)
        #expect(result.change.after == 1_200)
        #expect(result.seasonComputerNetGainAfter == 0)
      }
    }
  }

  @Test(
    "§4.5 Invariant 4: computer matches never count toward league records or PlayerStats summaries")
  func invariant4ComputerExcludedFromLeagueRecords() {
    #expect(RatingSystem.countsTowardLeagueRecords(isComputerMatch: true) == false)
    #expect(RatingSystem.countsTowardLeagueRecords(isComputerMatch: false) == true)

    var acc = PlayerStatsAccumulator()
    acc.record(
      CompletedHumanMatchRecord(
        isComputerMatch: true,
        outcome: .youWon,
        endReason: .completed,
        yourTotalHalfPoints: 24,
        opponentTotalHalfPoints: 0,
        turns: []
      ))
    #expect(acc.completedHumanMatches == 0)
  }

  @Test(
    "§4.5 Invariant 5: computer picks using only public visible state (independent of hidden opponent pending move)"
  )
  func invariant5ComputerUsesPublicInfoOnly() throws {
    var rngA = SeededRandomNumberGenerator(seed: 101)
    let baseState = MatchState.start(
      p1Base: .radical,
      p2Base: .moderate,
      rules: .v4Online,
      using: &rngA
    )

    let stateWithRadical = try MatchReducer.reduce(
      state: baseState,
      event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .radical)
    ).state
    let stateWithLiberal = try MatchReducer.reduce(
      state: baseState,
      event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .liberal)
    ).state

    // Prove the underlying hidden moves genuinely differ while P2's visible view hides them!
    #expect(stateWithRadical.pendingP1Move == .radical)
    #expect(stateWithLiberal.pendingP1Move == .liberal)
    #expect(baseState.pendingP1Move == nil)
    #expect(stateWithRadical.visibleState(for: .playerTwo).opponentHasSubmitted == true)
    #expect(baseState.visibleState(for: .playerTwo).opponentHasSubmitted == false)

    for difficulty in ComputerMatchDifficulty.allCases {
      for seed in UInt64(1)...UInt64(25) {
        var r0 = SeededRandomNumberGenerator(seed: seed)
        var r1 = SeededRandomNumberGenerator(seed: seed)
        var r2 = SeededRandomNumberGenerator(seed: seed)
        let move0 = RatingSystem.choosePublicComputerMove(
          difficulty: difficulty,
          visibleState: baseState.visibleState(for: .playerTwo),
          rules: .v4Online,
          using: &r0
        )
        let move1 = RatingSystem.choosePublicComputerMove(
          difficulty: difficulty,
          visibleState: stateWithRadical.visibleState(for: .playerTwo),
          rules: .v4Online,
          using: &r1
        )
        let move2 = RatingSystem.choosePublicComputerMove(
          difficulty: difficulty,
          visibleState: stateWithLiberal.visibleState(for: .playerTwo),
          rules: .v4Online,
          using: &r2
        )
        #expect(move0 == move1)
        #expect(move1 == move2)
      }
    }
  }

  // MARK: - Expected Score Table, Overflow Safety, Modifiers & Series Anti-Win-Trading

  @Test(
    "Expected score lookup table is anti-symmetric, clamped to [2200, 7800], and safe on extreme Int inputs"
  )
  func expectedScoreTableAndOverflowSafety() {
    #expect(RatingSystem.expectedScoreBps(ratingDiff: 0) == 5_000)
    #expect(RatingSystem.expectedScoreBps(ratingDiff: 100) == 6_401)
    #expect(RatingSystem.expectedScoreBps(ratingDiff: -100) == 10_000 - 6_401)
    #expect(RatingSystem.expectedScoreBps(ratingDiff: 200) == 7_597)
    #expect(RatingSystem.expectedScoreBps(ratingDiff: -200) == 10_000 - 7_597)
    #expect(RatingSystem.expectedScoreBps(ratingDiff: 400) == 7_800)
    #expect(RatingSystem.expectedScoreBps(ratingDiff: -400) == 2_200)
    #expect(RatingSystem.expectedScoreBps(ratingDiff: 200, topicAdvantageBps: 300) == 7_800)
    #expect(RatingSystem.expectedScoreBps(ratingDiff: -200, topicAdvantageBps: -300) == 2_200)
    #expect(RatingSystem.expectedScoreBps(ratingDiff: 5) == 5_072)

    // Extreme Int values must never trap
    #expect(RatingSystem.expectedScoreBps(ratingDiff: Int.min) == 2_200)
    #expect(RatingSystem.expectedScoreBps(ratingDiff: Int.max) == 7_800)
    #expect(RatingSystem.apply(100, to: Int.max) == Int.max)
    #expect(RatingSystem.apply(-100, to: 0) == 0)

    let extremeP1 = RatingPlayerSnapshot(
      rating: Int.max, completedHumanMatches: Int.max, seasonHumanMatches: Int.max,
      seasonHumanWins: Int.max)
    let extremeP2 = RatingPlayerSnapshot(rating: -100)
    let extremeRes = RatingSystem.resolveHumanMatch(
      p1: extremeP1, p2: extremeP2, outcome: .winner(.playerOne), endReason: .completed,
      p1HalfPoints: 24, p2HalfPoints: 0)
    #expect(extremeRes.playerOne.after == Int.max)
    #expect(extremeRes.playerTwo.after == 0)
  }

  @Test(
    "Margin nudge, quarterly compression, Double Down 2x, REALPOLITIK 3x, veteran season bonus, and series cap"
  )
  func modifiersAndSeriesAntiWinTrading() {
    #expect(RatingSystem.compress(1_600) == 1_400)
    #expect(RatingSystem.compress(1_200) == 1_200)
    #expect(RatingSystem.compress(1_000) == 1_100)

    let p1 = RatingPlayerSnapshot(
      rating: 1_200, completedHumanMatches: 6, seasonHumanMatches: 6, seasonHumanWins: 3)
    let p2 = RatingPlayerSnapshot(
      rating: 1_200, completedHumanMatches: 6, seasonHumanMatches: 6, seasonHumanWins: 3)

    // Even match, close margin (<6 half-pts): +16 / -16
    let close = RatingSystem.resolveHumanMatch(
      p1: p1, p2: p2, outcome: .winner(.playerOne), endReason: .completed,
      p1HalfPoints: 24, p2HalfPoints: 20
    )
    #expect(close.playerOne.delta == 16)
    #expect(close.playerTwo.delta == -16)

    // Medium margin (6..<12 half-pts): +17 / -17
    let solid = RatingSystem.resolveHumanMatch(
      p1: p1, p2: p2, outcome: .winner(.playerOne), endReason: .completed,
      p1HalfPoints: 24, p2HalfPoints: 18
    )
    #expect(solid.playerOne.delta == 17)
    #expect(solid.playerTwo.delta == -17)

    // Blowout margin (>=12 half-pts): +19 / -19
    let blowout = RatingSystem.resolveHumanMatch(
      p1: p1, p2: p2, outcome: .winner(.playerOne), endReason: .completed,
      p1HalfPoints: 24, p2HalfPoints: 10
    )
    #expect(blowout.playerOne.delta == 19)
    #expect(blowout.playerTwo.delta == -19)

    // Double Down (2x) and REALPOLITIK (3x) within the first series (priorRatedSeries == 0)
    let doubleDown = RatingSystem.resolveHumanMatch(
      p1: p1, p2: p2, outcome: .winner(.playerOne), endReason: .completed,
      p1HalfPoints: 24, p2HalfPoints: 20, stakesMultiplier: 2,
      priorRatedSeriesWithOpponentLast24h: 0
    )
    #expect(doubleDown.playerOne.delta == 32)
    #expect(doubleDown.playerTwo.delta == -32)

    let realpolitik = RatingSystem.resolveHumanMatch(
      p1: p1, p2: p2, outcome: .winner(.playerOne), endReason: .completed,
      p1HalfPoints: 24, p2HalfPoints: 20, stakesMultiplier: 3,
      priorRatedSeriesWithOpponentLast24h: 0
    )
    #expect(realpolitik.playerOne.delta == 48)
    #expect(realpolitik.playerTwo.delta == -48)

    // Subsequent series against the same rival within 24h -> 0/0 unrated (anti-win-trading)
    let repeatSeries = RatingSystem.resolveHumanMatch(
      p1: p1, p2: p2, outcome: .winner(.playerOne), endReason: .completed,
      p1HalfPoints: 24, p2HalfPoints: 20, stakesMultiplier: 2,
      priorRatedSeriesWithOpponentLast24h: 1
    )
    #expect(repeatSeries.playerOne.delta == 0)
    #expect(repeatSeries.playerTwo.delta == 0)

    // Veteran with 200 lifetime matches who is 15-5 (75%) THIS season gets seasonal +1 bonus!
    let veteran = RatingPlayerSnapshot(
      rating: 1_200, completedHumanMatches: 200, seasonHumanMatches: 20, seasonHumanWins: 15)
    let vetWin = RatingSystem.resolveHumanMatch(
      p1: veteran, p2: p2, outcome: .winner(.playerOne), endReason: .completed,
      p1HalfPoints: 24, p2HalfPoints: 20
    )
    #expect(vetWin.playerOne.delta == 17)  // 16 base + 1 seasonal active-winner bonus

    // Double forfeit is 0/0
    let dblForfeit = RatingSystem.resolveHumanMatch(
      p1: p1, p2: p2, outcome: .draw, endReason: .doubleForfeit,
      p1HalfPoints: 10, p2HalfPoints: 6
    )
    #expect(dblForfeit.playerOne.delta == 0)
    #expect(dblForfeit.playerTwo.delta == 0)
  }

  // MARK: - Active-Winner Ladder Simulation

  @Test(
    "Active-Winner curve visibly rewards high-volume winners over campers while giving 50% WR spammers zero boost"
  )
  func activeWinnerLadderSimulation() {
    let equalRival = RatingPlayerSnapshot(
      rating: 1_200, completedHumanMatches: 20, seasonHumanMatches: 20, seasonHumanWins: 10)

    // 1. 5-0 camper (damped early wins: strictly below flat 5 * ~16 = ~1273)
    var camperRating = RatingSystem.startingRating
    var camperWins = 0
    for m in 0..<5 {
      let snap = RatingPlayerSnapshot(
        rating: camperRating, completedHumanMatches: m, seasonHumanMatches: m,
        seasonHumanWins: camperWins)
      let res = RatingSystem.resolveHumanMatch(
        p1: snap, p2: equalRival, outcome: .winner(.playerOne), endReason: .completed,
        p1HalfPoints: 24, p2HalfPoints: 20
      )
      camperRating = res.playerOne.after
      camperWins += 1
    }

    // 2. 40-match 75% WR active winner (30W / 10L) vs equal-rated rivals
    // Flat K=32 against equal-rated rivals gives +16*(30-10) = +320 -> 1520.
    // Active-winner bonus pushes an established high-WR player meaningfully ABOVE flat 1520!
    var activeRating = RatingSystem.startingRating
    var activeWins = 0
    for m in 0..<40 {
      let isWin = (m % 4) != 3
      let snap = RatingPlayerSnapshot(
        rating: activeRating, completedHumanMatches: m, seasonHumanMatches: m,
        seasonHumanWins: activeWins)
      let res = RatingSystem.resolveHumanMatch(
        p1: snap,
        p2: RatingPlayerSnapshot(
          rating: activeRating, completedHumanMatches: 20, seasonHumanMatches: 20,
          seasonHumanWins: 10),
        outcome: isWin ? .winner(.playerOne) : .winner(.playerTwo),
        endReason: .completed,
        p1HalfPoints: isWin ? 24 : 20,
        p2HalfPoints: isWin ? 20 : 24
      )
      activeRating = res.playerOne.after
      if isWin { activeWins += 1 }
    }

    // 3. 40-match 50% WR volume spammer (20W / 20L): zero bonus, stays below/at 1200!
    var spammerRating = RatingSystem.startingRating
    var spammerWins = 0
    for m in 0..<40 {
      let isWin = (m % 2) == 0
      let snap = RatingPlayerSnapshot(
        rating: spammerRating, completedHumanMatches: m, seasonHumanMatches: m,
        seasonHumanWins: spammerWins)
      let res = RatingSystem.resolveHumanMatch(
        p1: snap,
        p2: RatingPlayerSnapshot(
          rating: spammerRating, completedHumanMatches: 20, seasonHumanMatches: 20,
          seasonHumanWins: 10),
        outcome: isWin ? .winner(.playerOne) : .winner(.playerTwo),
        endReason: .completed,
        p1HalfPoints: isWin ? 24 : 20,
        p2HalfPoints: isWin ? 20 : 24
      )
      spammerRating = res.playerOne.after
      if isWin { spammerWins += 1 }
    }

    print(
      "[Active-Winner Sim] 5-0 camper=\(camperRating), 40m 75%WR active=\(activeRating), 40m 50%WR spammer=\(spammerRating)"
    )
    // Early dampener keeps 5-0 camper below flat-K (~1273)
    #expect(camperRating < 1_265)
    // Active-winner bonus pushes 40m 75% WR player strictly above flat-K (1520)
    #expect(activeRating > 1_520)
    #expect(activeRating > camperRating + 250)
    // 50% WR spammer earns ZERO volume bonus (never rises above 1200)
    #expect(spammerRating <= 1_200)
  }

  // MARK: - Monte Carlo 5,000-Match Simulation (v4 15-turn + First to 12.0 pts)

  @Test(
    "Monte Carlo 5,000-match simulation validates v4 15-turn targetHalfPoints=24 vs 20 and skill separation"
  )
  func monteCarlo5000MatchSimulation() throws {
    struct SimStats {
      var p1Wins = 0
      var p2Wins = 0
      var draws = 0
      var totalTurns = 0
      var knockouts = 0
    }

    func runSim(
      count: Int,
      rules: RuleSet,
      p1Strategy: ComputerStrategy,
      p2Strategy: ComputerStrategy,
      seedOffset: UInt64
    ) throws -> SimStats {
      var stats = SimStats()
      for i in 0..<count {
        var rng = SeededRandomNumberGenerator(seed: seedOffset + UInt64(i) * 31 + 7)
        let p1Bases = CategoryBaseProfile(
          bases: Dictionary(
            uniqueKeysWithValues: TopicCategory.allCases.map {
              ($0, Ideology.allCases.randomElement(using: &rng) ?? .moderate)
            }),
          defaultBase: .moderate
        )
        let p2Bases = CategoryBaseProfile(
          bases: Dictionary(
            uniqueKeysWithValues: TopicCategory.allCases.map {
              ($0, Ideology.allCases.randomElement(using: &rng) ?? .moderate)
            }),
          defaultBase: .moderate
        )
        var state = MatchState.start(
          p1Bases: p1Bases,
          p2Bases: p2Bases,
          rules: rules,
          using: &rng
        )
        while case .awaitingMoves(let turnIndex, let isSuddenDeath) = state.phase {
          let upcoming = isSuddenDeath ? nil : state.schedule.upcomingCategory(afterTurn: turnIndex)
          let turnsLeft =
            isSuddenDeath ? 1 : state.schedule.turnsRemainingInCurrentCategory(atTurn: turnIndex)
          let m1 = ComputerOpponent.chooseMove(
            strategy: p1Strategy,
            myAnchor: state.p1Anchor,
            myBase: state.currentP1Base,
            opponentBase: state.currentP2Base,
            opponentAnchor: state.p2Anchor,
            nextCategoryBase: upcoming.map { state.p1Bases.base(for: $0.category) },
            turnsRemainingInCategory: turnsLeft,
            enforceDialWindow: rules.enforceDialWindow,
            rules: rules,
            using: &rng
          )
          let m2 = ComputerOpponent.chooseMove(
            strategy: p2Strategy,
            myAnchor: state.p2Anchor,
            myBase: state.currentP2Base,
            opponentBase: state.currentP1Base,
            opponentAnchor: state.p1Anchor,
            nextCategoryBase: upcoming.map { state.p2Bases.base(for: $0.category) },
            turnsRemainingInCategory: turnsLeft,
            enforceDialWindow: rules.enforceDialWindow,
            rules: rules,
            using: &rng
          )
          state = try MatchReducer.reduce(
            state: state,
            event: .submitMove(seat: .playerOne, turnIndex: turnIndex, ideology: m1)
          ).state
          state = try MatchReducer.reduce(
            state: state,
            event: .submitMove(seat: .playerTwo, turnIndex: turnIndex, ideology: m2)
          ).state
        }
        stats.totalTurns += state.history.count
        if state.history.count < rules.standardTurns {
          stats.knockouts += 1
        }
        switch state.phase {
        case .finished(.winner(.playerOne)): stats.p1Wins += 1
        case .finished(.winner(.playerTwo)): stats.p2Wins += 1
        case .finished(.draw): stats.draws += 1
        case .awaitingMoves: break
        }
      }
      return stats
    }

    let rules24 = RuleSet.v4Online
    let rules20 = RuleSet(
      version: 4,
      categoriesPerMatch: 5,
      questionsPerCategory: 3,
      turnTimeLimitMilliseconds: 20_000,
      targetHalfPoints: 20,
      autoPickOnTimeout: true,
      fastForwardAutoPickThreshold: 2
    )

    let stratVsRandom24 = try runSim(
      count: 2_000, rules: rules24, p1Strategy: .strategist, p2Strategy: .random, seedOffset: 1_000)
    let stratVsOptimal24 = try runSim(
      count: 2_000, rules: rules24, p1Strategy: .strategist, p2Strategy: .optimal,
      seedOffset: 50_000)
    let stratVsOptimal20 = try runSim(
      count: 1_000, rules: rules20, p1Strategy: .strategist, p2Strategy: .optimal,
      seedOffset: 90_000)

    let avgTurnsRandom24 = (stratVsRandom24.totalTurns * 10) / 2_000
    let avgTurnsOpt24 = (stratVsOptimal24.totalTurns * 10) / 2_000
    let avgTurnsOpt20 = (stratVsOptimal20.totalTurns * 10) / 1_000

    print(
      "[MonteCarlo 5000] stratVsRandom(24): P1=\(stratVsRandom24.p1Wins)/2000, KO=\(stratVsRandom24.knockouts), avgTurns=\(avgTurnsRandom24)/10"
    )
    print(
      "[MonteCarlo 5000] stratVsOptimal(24): P1=\(stratVsOptimal24.p1Wins)/2000, KO=\(stratVsOptimal24.knockouts), avgTurns=\(avgTurnsOpt24)/10"
    )
    print(
      "[MonteCarlo 5000] stratVsOptimal(20): P1=\(stratVsOptimal20.p1Wins)/1000, KO=\(stratVsOptimal20.knockouts), avgTurns=\(avgTurnsOpt20)/10"
    )

    #expect(stratVsRandom24.p1Wins > 1_400)
    #expect(stratVsOptimal24.p1Wins > 1_100)
    #expect(avgTurnsOpt24 > avgTurnsOpt20)
    #expect(stratVsRandom24.knockouts > 0)
  }
}
