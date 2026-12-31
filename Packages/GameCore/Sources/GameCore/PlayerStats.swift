public enum PlayerStatsConstants {
  public static let minimumHumanMatchesForTendencies: Int = 10
  public static let minimumHumanMatchesForStandings: Int = 5
  public static let recentFormLimit: Int = 5
  public static let closeMatchMaxMarginHalfPoints: Int = 4
  public static let comebackMinDeficitHalfPoints: Int = 4
  public static let v6CloseMatchMaxMarginHalfPoints: Int = 12
  public static let v6ComebackMinDeficitHalfPoints: Int = 16
}

public enum PickSpeedTier: String, CaseIterable, Codable, Hashable, Sendable {
  case lightning
  case measured
  case deliberate

  public static func bucket(forMilliseconds ms: Int) -> PickSpeedTier {
    if ms < 4_000 {
      return .lightning
    } else if ms <= 10_000 {
      return .measured
    } else {
      return .deliberate
    }
  }
}

public struct MatchTurnTelemetry: Codable, Hashable, Sendable {
  public let category: TopicCategory
  public let yourBase: Ideology
  public let opponentBase: Ideology
  public let yourPartyBase: Ideology?
  public let opponentPartyBase: Ideology?
  public let useDualPartyScoring: Bool
  public let useHorseshoeRules: Bool
  public let yourMove: Ideology?
  public let opponentMove: Ideology?
  public let yourAnchorBefore: Ideology
  public let yourDeltaHalfPoints: Int
  public let opponentDeltaHalfPoints: Int
  public let isAutoPick: Bool
  public let opponentIsAutoPick: Bool
  public let latencyMilliseconds: Int?

  public init(
    category: TopicCategory,
    yourBase: Ideology,
    opponentBase: Ideology,
    yourPartyBase: Ideology? = nil,
    opponentPartyBase: Ideology? = nil,
    useDualPartyScoring: Bool = false,
    useHorseshoeRules: Bool = false,
    yourMove: Ideology?,
    opponentMove: Ideology?,
    yourAnchorBefore: Ideology,
    yourDeltaHalfPoints: Int,
    opponentDeltaHalfPoints: Int,
    isAutoPick: Bool = false,
    opponentIsAutoPick: Bool = false,
    latencyMilliseconds: Int? = nil
  ) {
    self.category = category
    self.yourBase = yourBase
    self.opponentBase = opponentBase
    self.yourPartyBase = yourPartyBase
    self.opponentPartyBase = opponentPartyBase
    self.useDualPartyScoring = useDualPartyScoring
    self.useHorseshoeRules = useHorseshoeRules
    self.yourMove = yourMove
    self.opponentMove = opponentMove
    self.yourAnchorBefore = yourAnchorBefore
    self.yourDeltaHalfPoints = yourDeltaHalfPoints
    self.opponentDeltaHalfPoints = opponentDeltaHalfPoints
    self.isAutoPick = isAutoPick
    self.opponentIsAutoPick = opponentIsAutoPick
    self.latencyMilliseconds = latencyMilliseconds
  }

  private enum CodingKeys: String, CodingKey {
    case category
    case yourBase
    case opponentBase
    case yourPartyBase
    case opponentPartyBase
    case useDualPartyScoring
    case useHorseshoeRules
    case yourMove
    case opponentMove
    case yourAnchorBefore
    case yourDeltaHalfPoints
    case opponentDeltaHalfPoints
    case isAutoPick
    case opponentIsAutoPick
    case latencyMilliseconds
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self.category = try container.decode(TopicCategory.self, forKey: .category)
    self.yourBase = try container.decode(Ideology.self, forKey: .yourBase)
    self.opponentBase = try container.decode(Ideology.self, forKey: .opponentBase)
    self.yourPartyBase = try container.decodeIfPresent(Ideology.self, forKey: .yourPartyBase)
    self.opponentPartyBase = try container.decodeIfPresent(
      Ideology.self, forKey: .opponentPartyBase)
    self.useDualPartyScoring =
      try container.decodeIfPresent(Bool.self, forKey: .useDualPartyScoring) ?? false
    self.useHorseshoeRules =
      try container.decodeIfPresent(Bool.self, forKey: .useHorseshoeRules) ?? false
    self.yourMove = try container.decodeIfPresent(Ideology.self, forKey: .yourMove)
    self.opponentMove = try container.decodeIfPresent(Ideology.self, forKey: .opponentMove)
    self.yourAnchorBefore = try container.decode(Ideology.self, forKey: .yourAnchorBefore)
    self.yourDeltaHalfPoints = try container.decode(Int.self, forKey: .yourDeltaHalfPoints)
    self.opponentDeltaHalfPoints = try container.decode(Int.self, forKey: .opponentDeltaHalfPoints)
    self.isAutoPick = try container.decodeIfPresent(Bool.self, forKey: .isAutoPick) ?? false
    self.opponentIsAutoPick =
      try container.decodeIfPresent(Bool.self, forKey: .opponentIsAutoPick) ?? false
    self.latencyMilliseconds = try container.decodeIfPresent(
      Int.self, forKey: .latencyMilliseconds)
  }
}

public struct CompletedHumanMatchRecord: Codable, Hashable, Sendable {
  public let isComputerMatch: Bool
  public let outcome: VisibleMatchOutcome
  public let endReason: MatchEndReason
  public let yourTotalHalfPoints: Int
  public let opponentTotalHalfPoints: Int
  public let stakesMultiplier: Int
  public let turns: [MatchTurnTelemetry]

  public init(
    isComputerMatch: Bool = false,
    outcome: VisibleMatchOutcome,
    endReason: MatchEndReason,
    yourTotalHalfPoints: Int,
    opponentTotalHalfPoints: Int,
    stakesMultiplier: Int = 1,
    turns: [MatchTurnTelemetry]
  ) {
    self.isComputerMatch = isComputerMatch
    self.outcome = outcome
    self.endReason = endReason
    self.yourTotalHalfPoints = yourTotalHalfPoints
    self.opponentTotalHalfPoints = opponentTotalHalfPoints
    self.stakesMultiplier = stakesMultiplier
    self.turns = turns
  }
}

public struct PlayerReportCard: Codable, Hashable, Sendable {
  public let completedHumanMatches: Int
  public let minimumMatchesRequired: Int
  public let hasEnoughData: Bool
  public let wins: Int
  public let losses: Int
  public let draws: Int
  public let recentForm: [RelativeWinner]
  public let strongestCategory: TopicCategory?
  public let weakestCategory: TopicCategory?
  public let loyaltyRateBps: Int?
  public let holdRateBps: Int?
  public let averagePickMilliseconds: Int?
  public let postWinHoldRateBps: Int?
  public let postLossShiftRateBps: Int?
  public let comebackWins: Int

  public init(
    completedHumanMatches: Int,
    minimumMatchesRequired: Int = PlayerStatsConstants.minimumHumanMatchesForTendencies,
    hasEnoughData: Bool,
    wins: Int,
    losses: Int,
    draws: Int,
    recentForm: [RelativeWinner],
    strongestCategory: TopicCategory?,
    weakestCategory: TopicCategory?,
    loyaltyRateBps: Int?,
    holdRateBps: Int?,
    averagePickMilliseconds: Int?,
    postWinHoldRateBps: Int?,
    postLossShiftRateBps: Int?,
    comebackWins: Int
  ) {
    self.completedHumanMatches = completedHumanMatches
    self.minimumMatchesRequired = minimumMatchesRequired
    self.hasEnoughData = hasEnoughData
    self.wins = wins
    self.losses = losses
    self.draws = draws
    self.recentForm = recentForm
    self.strongestCategory = strongestCategory
    self.weakestCategory = weakestCategory
    self.loyaltyRateBps = loyaltyRateBps
    self.holdRateBps = holdRateBps
    self.averagePickMilliseconds = averagePickMilliseconds
    self.postWinHoldRateBps = postWinHoldRateBps
    self.postLossShiftRateBps = postLossShiftRateBps
    self.comebackWins = comebackWins
  }
}

public struct CategoryStatLine: Codable, Hashable, Sendable {
  public let category: TopicCategory
  public let turnsPlayed: Int
  public let turnsWon: Int
  public let turnsLost: Int
  public let turnsTied: Int
  public let halfPointsScored: Int
  public let halfPointsConceded: Int
  public let winRateBps: Int

  public init(
    category: TopicCategory,
    turnsPlayed: Int,
    turnsWon: Int,
    turnsLost: Int,
    turnsTied: Int,
    halfPointsScored: Int,
    halfPointsConceded: Int,
    winRateBps: Int
  ) {
    self.category = category
    self.turnsPlayed = turnsPlayed
    self.turnsWon = turnsWon
    self.turnsLost = turnsLost
    self.turnsTied = turnsTied
    self.halfPointsScored = halfPointsScored
    self.halfPointsConceded = halfPointsConceded
    self.winRateBps = winRateBps
  }
}

public struct BaseMatchupStatLine: Codable, Hashable, Sendable {
  public let gap: Int
  public let turnsPlayed: Int
  public let turnsWon: Int
  public let halfPointsScored: Int
  public let halfPointsConceded: Int
  public let winRateBps: Int

  public init(
    gap: Int,
    turnsPlayed: Int,
    turnsWon: Int,
    halfPointsScored: Int,
    halfPointsConceded: Int,
    winRateBps: Int
  ) {
    self.gap = gap
    self.turnsPlayed = turnsPlayed
    self.turnsWon = turnsWon
    self.halfPointsScored = halfPointsScored
    self.halfPointsConceded = halfPointsConceded
    self.winRateBps = winRateBps
  }
}

public struct SpeedBucketStatLine: Codable, Hashable, Sendable {
  public let bucket: PickSpeedTier
  public let turnsPlayed: Int
  public let turnsWon: Int
  public let halfPointsScored: Int
  public let winRateBps: Int

  public init(
    bucket: PickSpeedTier,
    turnsPlayed: Int,
    turnsWon: Int,
    halfPointsScored: Int,
    winRateBps: Int
  ) {
    self.bucket = bucket
    self.turnsPlayed = turnsPlayed
    self.turnsWon = turnsWon
    self.halfPointsScored = halfPointsScored
    self.winRateBps = winRateBps
  }
}

public struct YourStatsSummary: Codable, Hashable, Sendable {
  public let completedHumanMatches: Int
  public let wins: Int
  public let losses: Int
  public let draws: Int
  public let recentForm: [RelativeWinner]
  public let totalManualTurns: Int
  public let actualHalfPointsScored: Int
  public let expectedHalfPointsScored: Int
  public let halfPointsAboveExpected: Int
  public let loyaltyRateBps: Int?
  public let holdRateBps: Int?
  public let shiftLeftRateBps: Int?
  public let shiftRightRateBps: Int?
  public let favoritePick: Ideology?
  public let postWinHoldRateBps: Int?
  public let postLossShiftRateBps: Int?
  public let averagePickMilliseconds: Int?
  public let closeMatches: Int
  public let closeMatchWins: Int
  public let comebackWins: Int
  public let categoryStats: [CategoryStatLine]
  public let baseMatchupStats: [BaseMatchupStatLine]
  public let speedBucketStats: [SpeedBucketStatLine]
  public let reportCard: PlayerReportCard

  public init(
    completedHumanMatches: Int,
    wins: Int,
    losses: Int,
    draws: Int,
    recentForm: [RelativeWinner],
    totalManualTurns: Int,
    actualHalfPointsScored: Int,
    expectedHalfPointsScored: Int,
    halfPointsAboveExpected: Int,
    loyaltyRateBps: Int?,
    holdRateBps: Int?,
    shiftLeftRateBps: Int?,
    shiftRightRateBps: Int?,
    favoritePick: Ideology?,
    postWinHoldRateBps: Int?,
    postLossShiftRateBps: Int?,
    averagePickMilliseconds: Int?,
    closeMatches: Int,
    closeMatchWins: Int,
    comebackWins: Int,
    categoryStats: [CategoryStatLine],
    baseMatchupStats: [BaseMatchupStatLine],
    speedBucketStats: [SpeedBucketStatLine],
    reportCard: PlayerReportCard
  ) {
    self.completedHumanMatches = completedHumanMatches
    self.wins = wins
    self.losses = losses
    self.draws = draws
    self.recentForm = recentForm
    self.totalManualTurns = totalManualTurns
    self.actualHalfPointsScored = actualHalfPointsScored
    self.expectedHalfPointsScored = expectedHalfPointsScored
    self.halfPointsAboveExpected = halfPointsAboveExpected
    self.loyaltyRateBps = loyaltyRateBps
    self.holdRateBps = holdRateBps
    self.shiftLeftRateBps = shiftLeftRateBps
    self.shiftRightRateBps = shiftRightRateBps
    self.favoritePick = favoritePick
    self.postWinHoldRateBps = postWinHoldRateBps
    self.postLossShiftRateBps = postLossShiftRateBps
    self.averagePickMilliseconds = averagePickMilliseconds
    self.closeMatches = closeMatches
    self.closeMatchWins = closeMatchWins
    self.comebackWins = comebackWins
    self.categoryStats = categoryStats
    self.baseMatchupStats = baseMatchupStats
    self.speedBucketStats = speedBucketStats
    self.reportCard = reportCard
  }
}

public struct PlayerStatsAccumulator: Codable, Hashable, Sendable {
  private struct CategoryBucket: Codable, Hashable, Sendable {
    var turnsPlayed: Int = 0
    var turnsWon: Int = 0
    var turnsLost: Int = 0
    var turnsTied: Int = 0
    var halfPointsScored: Int = 0
    var halfPointsConceded: Int = 0
  }

  private struct GapBucket: Codable, Hashable, Sendable {
    var turnsPlayed: Int = 0
    var turnsWon: Int = 0
    var halfPointsScored: Int = 0
    var halfPointsConceded: Int = 0
  }

  private struct SpeedBucket: Codable, Hashable, Sendable {
    var turnsPlayed: Int = 0
    var turnsWon: Int = 0
    var halfPointsScored: Int = 0
  }

  public private(set) var completedHumanMatches: Int = 0
  public private(set) var wins: Int = 0
  public private(set) var losses: Int = 0
  public private(set) var draws: Int = 0
  private var recentForm: [RelativeWinner] = []

  private var totalManualTurns: Int = 0
  private var actualHalfPointsScored: Int = 0
  /// Exact Nash expected half-points accumulated in 1/10,000ths of a half-point.
  private var expectedHalfPointsBps: Int = 0

  private var loyalTurns: Int = 0
  private var holdTurns: Int = 0
  private var shiftLeftTurns: Int = 0
  private var shiftRightTurns: Int = 0
  private var pickCounts: [Int] = [0, 0, 0, 0, 0]

  private var postWinOpportunities: Int = 0
  private var postWinHolds: Int = 0
  private var postLossOpportunities: Int = 0
  private var postLossShifts: Int = 0

  private var latencyTurns: Int = 0
  private var totalLatencyMilliseconds: Int = 0

  private var closeMatches: Int = 0
  private var closeMatchWins: Int = 0
  private var comebackWins: Int = 0

  private var categories: [TopicCategory: CategoryBucket] = [:]
  private var gaps: [GapBucket] = Array(repeating: GapBucket(), count: 5)
  private var speedBuckets: [PickSpeedTier: SpeedBucket] = [:]

  public init() {}

  public mutating func record(_ match: CompletedHumanMatchRecord) {
    // §4.5 Invariant #4 & §4.7: Exclude computer matches and non-completed forfeits/double-forfeits
    // from report cards and the 10-match privacy gate.
    guard !match.isComputerMatch, match.endReason == .completed else { return }

    completedHumanMatches += 1
    let formEntry: RelativeWinner
    switch match.outcome {
    case .youWon:
      wins += 1
      formEntry = .you
    case .opponentWon:
      losses += 1
      formEntry = .opponent
    case .draw:
      draws += 1
      formEntry = .none
    }
    recentForm.append(formEntry)
    if recentForm.count > PlayerStatsConstants.recentFormLimit {
      recentForm.removeFirst(recentForm.count - PlayerStatsConstants.recentFormLimit)
    }

    let isV6PollMatch = match.turns.contains(where: \.useHorseshoeRules)
    let closeMarginCap =
      isV6PollMatch
      ? PlayerStatsConstants.v6CloseMatchMaxMarginHalfPoints
      : PlayerStatsConstants.closeMatchMaxMarginHalfPoints
    let comebackThreshold =
      isV6PollMatch
      ? PlayerStatsConstants.v6ComebackMinDeficitHalfPoints
      : PlayerStatsConstants.comebackMinDeficitHalfPoints

    if match.endReason == .completed {
      let margin = abs(match.yourTotalHalfPoints - match.opponentTotalHalfPoints)
      if margin <= closeMarginCap {
        closeMatches += 1
        if match.outcome == .youWon {
          closeMatchWins += 1
        }
      }
    }

    var runningYours = 0
    var runningTheirs = 0
    var maxDeficit = 0
    var previousManualOutcome: RelativeWinner? = nil

    for turn in match.turns {
      runningYours += turn.yourDeltaHalfPoints
      runningTheirs += turn.opponentDeltaHalfPoints
      let deficit = runningTheirs - runningYours
      if deficit > maxDeficit {
        maxDeficit = deficit
      }

      // Strictly exclude turns where either player was auto-picked or missed from tendency/speed/expected tallies.
      guard !turn.isAutoPick, !turn.opponentIsAutoPick, let yourMove = turn.yourMove,
        turn.opponentMove != nil
      else {
        previousManualOutcome = nil
        continue
      }

      let scoredHalfPoints = max(0, turn.yourDeltaHalfPoints)
      let concededHalfPoints = max(0, turn.opponentDeltaHalfPoints)

      totalManualTurns += 1
      actualHalfPointsScored += scoredHalfPoints
      pickCounts[yourMove.rawValue] += 1

      if yourMove == turn.yourBase {
        loyalTurns += 1
      }

      let transition = turn.yourAnchorBefore.dialTransition(for: yourMove)
      let isHold = (yourMove == turn.yourAnchorBefore)
      switch transition?.direction {
      case .hold:
        holdTurns += 1
      case .left:
        shiftLeftTurns += 1
      case .right:
        shiftRightTurns += 1
      case nil:
        if isHold {
          holdTurns += 1
        } else {
          // 2-step Flip-Flop teleport across the 5-slice ring: +2 mod 5 is clockwise (right),
          // +3 mod 5 (-2) is counter-clockwise (left).
          let ringDelta = (yourMove.rawValue - turn.yourAnchorBefore.rawValue + 5) % 5
          if ringDelta <= 2 {
            shiftRightTurns += 1
          } else {
            shiftLeftTurns += 1
          }
        }
      }

      if let prev = previousManualOutcome {
        switch prev {
        case .you:
          postWinOpportunities += 1
          if isHold { postWinHolds += 1 }
        case .opponent:
          postLossOpportunities += 1
          if !isHold { postLossShifts += 1 }
        case .none:
          break
        }
      }

      let turnWinner: RelativeWinner =
        if turn.yourDeltaHalfPoints > turn.opponentDeltaHalfPoints {
          .you
        } else if turn.opponentDeltaHalfPoints > turn.yourDeltaHalfPoints {
          .opponent
        } else {
          .none
        }
      previousManualOutcome = turnWinner

      // Category stats
      var cat = categories[turn.category] ?? CategoryBucket()
      cat.turnsPlayed += 1
      switch turnWinner {
      case .you: cat.turnsWon += 1
      case .opponent: cat.turnsLost += 1
      case .none: cat.turnsTied += 1
      }
      cat.halfPointsScored += scoredHalfPoints
      cat.halfPointsConceded += concededHalfPoints
      categories[turn.category] = cat

      // Base matchup stats & exact equilibrium expected half-points
      let gap = (turn.opponentBase.rawValue - turn.yourBase.rawValue + 5) % 5
      if turn.useHorseshoeRules {
        expectedHalfPointsBps += Self.v6ExpectedHalfPointsBps(
          yourBase: turn.yourBase,
          yourPartyBase: turn.yourPartyBase,
          yourAnchor: turn.yourAnchorBefore,
          opponentBase: turn.opponentBase,
          opponentPartyBase: turn.opponentPartyBase
        )
      } else if turn.useDualPartyScoring || turn.yourPartyBase != nil
        || turn.opponentPartyBase != nil
      {
        expectedHalfPointsBps += Self.v5ExpectedHalfPointsBps(
          yourBase: turn.yourBase,
          yourPartyBase: turn.yourPartyBase,
          opponentBase: turn.opponentBase,
          opponentPartyBase: turn.opponentPartyBase
        )
      } else {
        expectedHalfPointsBps += Self.nashExpectedHalfPointsBps(forGap: gap)
      }
      gaps[gap].turnsPlayed += 1
      if turnWinner == .you { gaps[gap].turnsWon += 1 }
      gaps[gap].halfPointsScored += scoredHalfPoints
      gaps[gap].halfPointsConceded += concededHalfPoints

      // Speed bucket stats
      if let ms = turn.latencyMilliseconds, ms >= 0 {
        latencyTurns += 1
        totalLatencyMilliseconds += ms
        let bucket = PickSpeedTier.bucket(forMilliseconds: ms)
        var sb = speedBuckets[bucket] ?? SpeedBucket()
        sb.turnsPlayed += 1
        if turnWinner == .you { sb.turnsWon += 1 }
        sb.halfPointsScored += scoredHalfPoints
        speedBuckets[bucket] = sb
      }
    }

    if match.outcome == .youWon && maxDeficit >= comebackThreshold {
      comebackWins += 1
    }
  }

  public func reportCard() -> PlayerReportCard {
    let hasEnough = completedHumanMatches >= PlayerStatsConstants.minimumHumanMatchesForTendencies
    guard hasEnough else {
      return PlayerReportCard(
        completedHumanMatches: completedHumanMatches,
        minimumMatchesRequired: PlayerStatsConstants.minimumHumanMatchesForTendencies,
        hasEnoughData: false,
        wins: 0,
        losses: 0,
        draws: 0,
        recentForm: [],
        strongestCategory: nil,
        weakestCategory: nil,
        loyaltyRateBps: nil,
        holdRateBps: nil,
        averagePickMilliseconds: nil,
        postWinHoldRateBps: nil,
        postLossShiftRateBps: nil,
        comebackWins: 0
      )
    }

    let catLines = buildCategoryStatLines().filter { $0.turnsPlayed > 0 }
    let strongest = catLines.max { lhs, rhs in
      if lhs.winRateBps != rhs.winRateBps { return lhs.winRateBps < rhs.winRateBps }
      if lhs.halfPointsScored != rhs.halfPointsScored {
        return lhs.halfPointsScored < rhs.halfPointsScored
      }
      return lhs.category.rawValue > rhs.category.rawValue
    }?.category
    let weakest: TopicCategory? =
      if catLines.count >= 2, let strongest {
        catLines
          .filter { $0.category != strongest }
          .min { lhs, rhs in
            if lhs.winRateBps != rhs.winRateBps { return lhs.winRateBps < rhs.winRateBps }
            if lhs.halfPointsScored != rhs.halfPointsScored {
              return lhs.halfPointsScored < rhs.halfPointsScored
            }
            return lhs.category.rawValue < rhs.category.rawValue
          }?.category
      } else {
        nil
      }

    return PlayerReportCard(
      completedHumanMatches: completedHumanMatches,
      minimumMatchesRequired: PlayerStatsConstants.minimumHumanMatchesForTendencies,
      hasEnoughData: true,
      wins: wins,
      losses: losses,
      draws: draws,
      recentForm: recentForm,
      strongestCategory: strongest,
      weakestCategory: weakest,
      loyaltyRateBps: Self.rateBps(numerator: loyalTurns, denominator: totalManualTurns),
      holdRateBps: Self.rateBps(numerator: holdTurns, denominator: totalManualTurns),
      averagePickMilliseconds: latencyTurns > 0 ? (totalLatencyMilliseconds / latencyTurns) : nil,
      postWinHoldRateBps: Self.rateBps(numerator: postWinHolds, denominator: postWinOpportunities),
      postLossShiftRateBps: Self.rateBps(
        numerator: postLossShifts, denominator: postLossOpportunities),
      comebackWins: comebackWins
    )
  }

  public func summary() -> YourStatsSummary {
    let expectedHP = (expectedHalfPointsBps + 5_000) / 10_000
    let favoritePick: Ideology? =
      if totalManualTurns > 0 {
        Ideology.allCases.max { lhs, rhs in
          let lc = pickCounts[lhs.rawValue]
          let rc = pickCounts[rhs.rawValue]
          if lc != rc { return lc < rc }
          return lhs.rawValue > rhs.rawValue
        }
      } else {
        nil
      }

    return YourStatsSummary(
      completedHumanMatches: completedHumanMatches,
      wins: wins,
      losses: losses,
      draws: draws,
      recentForm: recentForm,
      totalManualTurns: totalManualTurns,
      actualHalfPointsScored: actualHalfPointsScored,
      expectedHalfPointsScored: expectedHP,
      halfPointsAboveExpected: actualHalfPointsScored - expectedHP,
      loyaltyRateBps: Self.rateBps(numerator: loyalTurns, denominator: totalManualTurns),
      holdRateBps: Self.rateBps(numerator: holdTurns, denominator: totalManualTurns),
      shiftLeftRateBps: Self.rateBps(numerator: shiftLeftTurns, denominator: totalManualTurns),
      shiftRightRateBps: Self.rateBps(numerator: shiftRightTurns, denominator: totalManualTurns),
      favoritePick: favoritePick,
      postWinHoldRateBps: Self.rateBps(numerator: postWinHolds, denominator: postWinOpportunities),
      postLossShiftRateBps: Self.rateBps(
        numerator: postLossShifts, denominator: postLossOpportunities),
      averagePickMilliseconds: latencyTurns > 0 ? (totalLatencyMilliseconds / latencyTurns) : nil,
      closeMatches: closeMatches,
      closeMatchWins: closeMatchWins,
      comebackWins: comebackWins,
      categoryStats: buildCategoryStatLines(),
      baseMatchupStats: buildBaseMatchupStatLines(),
      speedBucketStats: buildSpeedBucketStatLines(),
      reportCard: reportCard()
    )
  }

  private func buildCategoryStatLines() -> [CategoryStatLine] {
    TopicCategory.allCases.map { category in
      let b = categories[category] ?? CategoryBucket()
      return CategoryStatLine(
        category: category,
        turnsPlayed: b.turnsPlayed,
        turnsWon: b.turnsWon,
        turnsLost: b.turnsLost,
        turnsTied: b.turnsTied,
        halfPointsScored: b.halfPointsScored,
        halfPointsConceded: b.halfPointsConceded,
        winRateBps: Self.rateBps(numerator: b.turnsWon, denominator: b.turnsPlayed) ?? 0
      )
    }
  }

  private func buildBaseMatchupStatLines() -> [BaseMatchupStatLine] {
    (0..<5).map { gap in
      let b = gaps[gap]
      return BaseMatchupStatLine(
        gap: gap,
        turnsPlayed: b.turnsPlayed,
        turnsWon: b.turnsWon,
        halfPointsScored: b.halfPointsScored,
        halfPointsConceded: b.halfPointsConceded,
        winRateBps: Self.rateBps(numerator: b.turnsWon, denominator: b.turnsPlayed) ?? 0
      )
    }
  }

  private func buildSpeedBucketStatLines() -> [SpeedBucketStatLine] {
    PickSpeedTier.allCases.map { bucket in
      let b = speedBuckets[bucket] ?? SpeedBucket()
      return SpeedBucketStatLine(
        bucket: bucket,
        turnsPlayed: b.turnsPlayed,
        turnsWon: b.turnsWon,
        halfPointsScored: b.halfPointsScored,
        winRateBps: Self.rateBps(numerator: b.turnsWon, denominator: b.turnsPlayed) ?? 0
      )
    }
  }

  private static func rateBps(numerator: Int, denominator: Int) -> Int? {
    guard denominator > 0 else { return nil }
    return (numerator * 10_000 + denominator / 2) / denominator
  }

  /// Exact Nash equilibrium expected half-points scored per turn in 1/10,000ths of a half-point (v3/v4).
  private static func nashExpectedHalfPointsBps(forGap gap: Int) -> Int {
    switch gap {
    case 0: 7_500  // 12 / 16
    case 1: 7_515  // 254 / 338
    case 2: 10_052  // 1932 / 1922
    case 3: 8_762  // 1684 / 1922
    default: 5_976  // 202 / 338
    }
  }

  /// Pure-integer v5 dual-scoring expected half-points per turn in 1/10,000ths of a half-point.
  private static func v5ExpectedHalfPointsBps(
    yourBase: Ideology,
    yourPartyBase: Ideology?,
    opponentBase: Ideology,
    opponentPartyBase: Ideology?
  ) -> Int {
    let p1Weights = ComputerOpponent.optimalDualWeights(
      myBase: yourBase,
      opponentBase: opponentBase,
      myPartyBase: yourPartyBase,
      opponentPartyBase: opponentPartyBase,
      rules: .v5Offline
    )
    let p2Weights = ComputerOpponent.optimalDualWeights(
      myBase: opponentBase,
      opponentBase: yourBase,
      myPartyBase: opponentPartyBase,
      opponentPartyBase: yourPartyBase,
      rules: .v5Offline
    )
    var weightedHalfPoints = 0
    var totalWeight = 0
    for m1 in Ideology.allCases {
      let w1 = p1Weights[m1.rawValue]
      guard w1 > 0 else { continue }
      for m2 in Ideology.allCases {
        let w2 = p2Weights[m2.rawValue]
        guard w2 > 0 else { continue }
        let weight = w1 * w2
        totalWeight += weight
        if m1.defeats(m2) {
          let hp = Scoring.halfPointsForWin(
            pick: m1, base: yourBase, partyBase: yourPartyBase, rules: .v5Offline)
          weightedHalfPoints += weight * hp
        }
      }
    }
    guard totalWeight > 0 else { return 11_200 }
    return (weightedHalfPoints * 10_000 + totalWeight / 2) / totalWeight
  }

  /// Pure-integer v6 Horseshoe expected positive half-points per turn in 1/10,000ths of a half-point.
  private static func v6ExpectedHalfPointsBps(
    yourBase: Ideology,
    yourPartyBase: Ideology?,
    yourAnchor: Ideology,
    opponentBase: Ideology,
    opponentPartyBase: Ideology?
  ) -> Int {
    let rules = RuleSet.v6Offline
    let p1Weights = ComputerOpponent.optimalDualWeights(
      myBase: yourBase,
      opponentBase: opponentBase,
      myPartyBase: yourPartyBase,
      opponentPartyBase: opponentPartyBase,
      myAnchor: yourAnchor,
      opponentAnchor: opponentBase,
      rules: rules
    )
    let p2Weights = ComputerOpponent.optimalDualWeights(
      myBase: opponentBase,
      opponentBase: yourBase,
      myPartyBase: opponentPartyBase,
      opponentPartyBase: yourPartyBase,
      myAnchor: opponentBase,
      opponentAnchor: yourAnchor,
      rules: rules
    )
    var weightedHalfPoints = 0
    var totalWeight = 0
    for m1 in Ideology.allCases {
      let w1 = p1Weights[m1.rawValue]
      guard w1 > 0 else { continue }
      for m2 in Ideology.allCases {
        let w2 = p2Weights[m2.rawValue]
        guard w2 > 0 else { continue }
        let weight = w1 * w2
        totalWeight += weight
        let score = Scoring.scoreTurn(
          p1Move: m1,
          p2Move: m2,
          p1Base: yourBase,
          p2Base: opponentBase,
          p1PartyBase: yourPartyBase,
          p2PartyBase: opponentPartyBase,
          p1Anchor: yourAnchor,
          p2Anchor: opponentBase,
          rules: rules
        )
        weightedHalfPoints += weight * max(0, score.p1HalfPoints)
      }
    }
    guard totalWeight > 0 else { return 43_000 }
    return (weightedHalfPoints * 10_000 + totalWeight / 2) / totalWeight
  }
}

public enum PlayerStatsAggregator {
  public static func buildSummary(from matches: [CompletedHumanMatchRecord]) -> YourStatsSummary {
    var accumulator = PlayerStatsAccumulator()
    for match in matches {
      accumulator.record(match)
    }
    return accumulator.summary()
  }
}
