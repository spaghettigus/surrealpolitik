public enum ComputerMatchDifficulty: String, CaseIterable, Codable, Hashable, Sendable {
  case easy
  case medium
  case hard

  public var strategy: ComputerStrategy {
    switch self {
    case .easy: .random
    case .medium: .optimal
    case .hard: .strategist
    }
  }

  public var winDelta: Int {
    switch self {
    case .easy: 1
    case .medium: 3
    case .hard: 6
    }
  }

  public var lossDelta: Int {
    switch self {
    case .easy: -4
    case .medium: -5
    case .hard: -6
    }
  }

  public var drawDelta: Int { 0 }

  public var displayName: String {
    switch self {
    case .easy: "Easy"
    case .medium: "Medium"
    case .hard: "Hard"
    }
  }
}

public enum RatingMatchKind: Codable, Hashable, Sendable {
  case rankedHuman
  case queueFallbackComputer(ComputerMatchDifficulty)
  case practice
}

public struct RatingPlayerSnapshot: Codable, Hashable, Sendable {
  public let rating: Int
  public let completedHumanMatches: Int
  public let seasonHumanWins: Int
  public let seasonComputerNetGain: Int

  public init(
    rating: Int = RatingSystem.startingRating,
    completedHumanMatches: Int = 0,
    seasonHumanWins: Int = 0,
    seasonComputerNetGain: Int = 0
  ) {
    self.rating = rating
    self.completedHumanMatches = completedHumanMatches
    self.seasonHumanWins = seasonHumanWins
    self.seasonComputerNetGain = seasonComputerNetGain
  }
}

public struct RatingChange: Codable, Hashable, Sendable {
  public let before: Int
  public let after: Int

  public var delta: Int {
    after - before
  }

  public init(before: Int, after: Int) {
    self.before = before
    self.after = after
  }
}

public struct MatchRatingOutcome: Codable, Hashable, Sendable {
  public let playerOne: RatingChange
  public let playerTwo: RatingChange
  public let playerOneComputerNetGainAfter: Int
  public let playerTwoComputerNetGainAfter: Int

  public init(
    playerOne: RatingChange,
    playerTwo: RatingChange,
    playerOneComputerNetGainAfter: Int,
    playerTwoComputerNetGainAfter: Int
  ) {
    self.playerOne = playerOne
    self.playerTwo = playerTwo
    self.playerOneComputerNetGainAfter = playerOneComputerNetGainAfter
    self.playerTwoComputerNetGainAfter = playerTwoComputerNetGainAfter
  }
}

public enum RatingSystem {
  public static let startingRating: Int = 1_200
  public static let minimumRating: Int = 0
  public static let baseK: Int = 32
  public static let expectedMinBps: Int = 2_200
  public static let expectedMaxBps: Int = 7_800
  public static let computerSeasonNetGainCap: Int = 30

  /// Exact integer logistic table for `round(10_000 / (1 + 10^(-d / 400)))`, `d = 0, 10, ..., 400`.
  private static let logisticTableBps: [Int] = [
    5_000, 5_144, 5_288, 5_431, 5_573, 5_715, 5_855, 5_994, 6_131, 6_267,
    6_401, 6_532, 6_661, 6_788, 6_912, 7_034, 7_153, 7_268, 7_381, 7_491,
    7_597, 7_701, 7_801, 7_898, 7_992, 8_083, 8_171, 8_255, 8_337, 8_415,
    8_490, 8_563, 8_632, 8_698, 8_762, 8_823, 8_882, 8_938, 8_991, 9_042,
    9_091,
  ]

  public static func compress(_ rating: Int) -> Int {
    startingRating + (rating - startingRating) / 2
  }

  public static func apply(_ delta: Int, to rating: Int) -> Int {
    max(minimumRating, rating + delta)
  }

  public static func countsTowardLeagueRecords(isComputerMatch: Bool) -> Bool {
    !isComputerMatch
  }

  public static func topicMatchupAdvantageBps(
    p1Bases: CategoryBaseProfile,
    p2Bases: CategoryBaseProfile,
    categories: [TopicCategory]
  ) -> Int {
    guard !categories.isEmpty else { return 0 }
    var sum = 0
    for category in categories {
      let b1 = p1Bases.base(for: category)
      let b2 = p2Bases.base(for: category)
      let gap = (b2.rawValue - b1.rawValue + 5) % 5
      switch gap {
      case 0: sum += 0
      case 1: sum += 77
      case 2: sum += 65
      case 3: sum -= 65
      default: sum -= 77
      }
    }
    let avg = sum / categories.count
    return min(300, max(-300, avg))
  }

  public static func expectedScoreBps(
    ratingDiff: Int,
    topicAdvantageBps: Int = 0
  ) -> Int {
    let absDiff = abs(ratingDiff)
    let basePositiveBps: Int
    if absDiff >= 400 {
      basePositiveBps = logisticTableBps[40]
    } else {
      let index = absDiff / 10
      let remainder = absDiff % 10
      let low = logisticTableBps[index]
      let high = logisticTableBps[index + 1]
      basePositiveBps = low + ((high - low) * remainder + 5) / 10
    }
    let raw = ratingDiff >= 0 ? basePositiveBps : (10_000 - basePositiveBps)
    return min(expectedMaxBps, max(expectedMinBps, raw + topicAdvantageBps))
  }

  public static func roundedKDelta(scoreBps: Int, expectedBps: Int, k: Int = baseK) -> Int {
    let numerator = k * (scoreBps - expectedBps)
    if numerator >= 0 {
      return (numerator + 5_000) / 10_000
    } else {
      return -((-numerator + 5_000) / 10_000)
    }
  }

  public static func resolveHumanMatch(
    p1: RatingPlayerSnapshot,
    p2: RatingPlayerSnapshot,
    outcome: MatchOutcome,
    endReason: MatchEndReason,
    p1HalfPoints: Int,
    p2HalfPoints: Int,
    p1Bases: CategoryBaseProfile? = nil,
    p2Bases: CategoryBaseProfile? = nil,
    categories: [TopicCategory] = [],
    stakesMultiplier: Int = 1,
    repeatedPairMatchesLast24h: Int = 0
  ) -> MatchRatingOutcome {
    if endReason == .doubleForfeit {
      return MatchRatingOutcome(
        playerOne: RatingChange(before: p1.rating, after: p1.rating),
        playerTwo: RatingChange(before: p2.rating, after: p2.rating),
        playerOneComputerNetGainAfter: p1.seasonComputerNetGain,
        playerTwoComputerNetGainAfter: p2.seasonComputerNetGain
      )
    }

    let topicAdv: Int =
      if let p1Bases, let p2Bases, !categories.isEmpty {
        topicMatchupAdvantageBps(p1Bases: p1Bases, p2Bases: p2Bases, categories: categories)
      } else {
        0
      }

    let p1Expected = expectedScoreBps(
      ratingDiff: p1.rating - p2.rating, topicAdvantageBps: topicAdv)
    let p2Expected = 10_000 - p1Expected

    let p1ScoreBps: Int
    switch outcome {
    case .winner(.playerOne): p1ScoreBps = 10_000
    case .winner(.playerTwo): p1ScoreBps = 0
    case .draw: p1ScoreBps = 5_000
    }
    let p2ScoreBps = 10_000 - p1ScoreBps

    var p1Delta = roundedKDelta(scoreBps: p1ScoreBps, expectedBps: p1Expected, k: baseK)
    var p2Delta = roundedKDelta(scoreBps: p2ScoreBps, expectedBps: p2Expected, k: baseK)

    if endReason == .completed {
      let margin = abs(p1HalfPoints - p2HalfPoints)
      let nudge = margin >= 12 ? 3 : (margin >= 6 ? 1 : 0)
      switch outcome {
      case .winner(.playerOne):
        p1Delta += nudge
        p2Delta -= nudge
      case .winner(.playerTwo):
        p2Delta += nudge
        p1Delta -= nudge
      case .draw:
        break
      }
    }

    switch outcome {
    case .winner(.playerOne):
      p1Delta = applyActiveWinnerCurve(winDelta: p1Delta, snapshot: p1)
    case .winner(.playerTwo):
      p2Delta = applyActiveWinnerCurve(winDelta: p2Delta, snapshot: p2)
    case .draw:
      break
    }

    let clampedMultiplier = min(max(stakesMultiplier, 1), 3)
    p1Delta *= clampedMultiplier
    p2Delta *= clampedMultiplier

    if repeatedPairMatchesLast24h == 1 {
      p1Delta /= 2
      p2Delta /= 2
    } else if repeatedPairMatchesLast24h >= 2 {
      p1Delta = 0
      p2Delta = 0
    }

    return MatchRatingOutcome(
      playerOne: RatingChange(before: p1.rating, after: apply(p1Delta, to: p1.rating)),
      playerTwo: RatingChange(before: p2.rating, after: apply(p2Delta, to: p2.rating)),
      playerOneComputerNetGainAfter: p1.seasonComputerNetGain,
      playerTwoComputerNetGainAfter: p2.seasonComputerNetGain
    )
  }

  public static func resolveComputerMatch(
    human: RatingPlayerSnapshot,
    difficulty: ComputerMatchDifficulty,
    isQueueFallback: Bool,
    outcome: VisibleMatchOutcome,
    endReason: MatchEndReason
  ) -> (change: RatingChange, seasonComputerNetGainAfter: Int) {
    if !isQueueFallback || endReason == .doubleForfeit {
      return (RatingChange(before: human.rating, after: human.rating), human.seasonComputerNetGain)
    }
    if human.seasonComputerNetGain >= computerSeasonNetGainCap {
      return (RatingChange(before: human.rating, after: human.rating), human.seasonComputerNetGain)
    }
    let raw: Int =
      switch outcome {
      case .youWon:
        min(difficulty.winDelta, computerSeasonNetGainCap - human.seasonComputerNetGain)
      case .opponentWon:
        difficulty.lossDelta
      case .draw:
        difficulty.drawDelta
      }
    let ratingAfter = apply(raw, to: human.rating)
    let appliedDelta = ratingAfter - human.rating
    return (
      RatingChange(before: human.rating, after: ratingAfter),
      human.seasonComputerNetGain + appliedDelta
    )
  }

  /// Picks a computer move using strictly public information (`PlayerVisibleMatchState`).
  public static func choosePublicComputerMove(
    difficulty: ComputerMatchDifficulty,
    visibleState: PlayerVisibleMatchState,
    rules: RuleSet,
    using rng: inout some RandomNumberGenerator
  ) -> Ideology {
    let nextBase: Ideology?
    let turnsRemaining: Int
    if case .awaitingMoves(let turnIndex, let isSuddenDeath) = visibleState.phase, !isSuddenDeath {
      let upcoming = visibleState.schedule.upcomingCategory(afterTurn: turnIndex)
      nextBase = upcoming.map { visibleState.myBases.base(for: $0.category) }
      turnsRemaining = visibleState.schedule.turnsRemainingInCurrentCategory(atTurn: turnIndex)
    } else {
      nextBase = nil
      turnsRemaining = 1
    }
    return ComputerOpponent.chooseMove(
      strategy: difficulty.strategy,
      myAnchor: visibleState.myAnchor,
      myBase: visibleState.myBase,
      opponentBase: visibleState.opponentBase,
      opponentAnchor: visibleState.opponentAnchor,
      nextCategoryBase: nextBase,
      turnsRemainingInCategory: turnsRemaining,
      enforceDialWindow: rules.enforceDialWindow,
      rules: rules,
      using: &rng
    )
  }

  private static func applyActiveWinnerCurve(
    winDelta: Int,
    snapshot: RatingPlayerSnapshot
  ) -> Int {
    if snapshot.completedHumanMatches < 5 {
      return max(7, (winDelta * 3) / 4)
    }
    if snapshot.completedHumanMatches >= 10
      && snapshot.seasonHumanWins * 100 >= snapshot.completedHumanMatches * 55
    {
      if snapshot.completedHumanMatches >= 50 {
        return winDelta + 3
      } else if snapshot.completedHumanMatches >= 25 {
        return winDelta + 2
      } else {
        return winDelta + 1
      }
    }
    return winDelta
  }
}
