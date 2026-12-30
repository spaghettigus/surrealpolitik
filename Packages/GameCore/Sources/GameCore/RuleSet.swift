public struct RuleSet: Codable, Hashable, Sendable {
  public static let currentVersion: Int = 5

  public let version: Int
  public let categoriesPerMatch: Int
  public let questionsPerCategory: Int
  public let standardTurns: Int
  public let maxSuddenDeathTurns: Int
  public let baseWinHalfPoints: Int
  public let adjacentWinHalfPoints: Int
  public let farWinHalfPoints: Int
  public let missedTurnOpponentHalfPoints: Int
  public let samePickHalfPoints: Int
  public let turnTimeLimitMilliseconds: Int?
  public let enforceDialWindow: Bool
  public let forfeitAfterConsecutiveMisses: Int?
  public let targetHalfPoints: Int?
  public let autoPickOnTimeout: Bool
  public let fastForwardAutoPickThreshold: Int?
  public let useDualPartyScoring: Bool
  public let unalignedWinHalfPoints: Int
  public let personalMatchBonusHalfPoints: Int
  public let partyMatchBonusHalfPoints: Int

  public var turnTimeLimit: Duration? {
    turnTimeLimitMilliseconds.map { .milliseconds($0) }
  }

  public init(
    version: Int = RuleSet.currentVersion,
    categoriesPerMatch: Int = 3,
    questionsPerCategory: Int = 3,
    standardTurns: Int? = nil,
    maxSuddenDeathTurns: Int = 3,
    baseWinHalfPoints: Int = 4,
    adjacentWinHalfPoints: Int = 2,
    farWinHalfPoints: Int = 1,
    missedTurnOpponentHalfPoints: Int = 2,
    samePickHalfPoints: Int = 0,
    turnTimeLimitMilliseconds: Int? = nil,
    enforceDialWindow: Bool = true,
    forfeitAfterConsecutiveMisses: Int? = nil,
    targetHalfPoints: Int? = nil,
    autoPickOnTimeout: Bool = false,
    fastForwardAutoPickThreshold: Int? = nil,
    useDualPartyScoring: Bool = false,
    unalignedWinHalfPoints: Int = 2,
    personalMatchBonusHalfPoints: Int = 2,
    partyMatchBonusHalfPoints: Int = 2
  ) {
    self.version = version
    self.categoriesPerMatch = categoriesPerMatch
    self.questionsPerCategory = questionsPerCategory
    self.standardTurns = standardTurns ?? (categoriesPerMatch * questionsPerCategory)
    self.maxSuddenDeathTurns = maxSuddenDeathTurns
    self.baseWinHalfPoints = baseWinHalfPoints
    self.adjacentWinHalfPoints = adjacentWinHalfPoints
    self.farWinHalfPoints = farWinHalfPoints
    self.missedTurnOpponentHalfPoints = missedTurnOpponentHalfPoints
    self.samePickHalfPoints = samePickHalfPoints
    self.turnTimeLimitMilliseconds = turnTimeLimitMilliseconds
    self.enforceDialWindow = enforceDialWindow
    self.forfeitAfterConsecutiveMisses = forfeitAfterConsecutiveMisses
    self.targetHalfPoints = targetHalfPoints
    self.autoPickOnTimeout = autoPickOnTimeout
    self.fastForwardAutoPickThreshold = fastForwardAutoPickThreshold
    self.useDualPartyScoring = useDualPartyScoring
    self.unalignedWinHalfPoints = unalignedWinHalfPoints
    self.personalMatchBonusHalfPoints = personalMatchBonusHalfPoints
    self.partyMatchBonusHalfPoints = partyMatchBonusHalfPoints
  }

  public init(
    version: Int = RuleSet.currentVersion,
    categoriesPerMatch: Int = 3,
    questionsPerCategory: Int = 3,
    standardTurns: Int? = nil,
    maxSuddenDeathTurns: Int = 3,
    baseWinHalfPoints: Int = 4,
    adjacentWinHalfPoints: Int = 2,
    farWinHalfPoints: Int = 1,
    missedTurnOpponentHalfPoints: Int = 2,
    samePickHalfPoints: Int = 0,
    turnTimeLimit: Duration?,
    enforceDialWindow: Bool = true,
    forfeitAfterConsecutiveMisses: Int? = nil,
    targetHalfPoints: Int? = nil,
    autoPickOnTimeout: Bool = false,
    fastForwardAutoPickThreshold: Int? = nil,
    useDualPartyScoring: Bool = false,
    unalignedWinHalfPoints: Int = 2,
    personalMatchBonusHalfPoints: Int = 2,
    partyMatchBonusHalfPoints: Int = 2
  ) {
    let millis: Int? = turnTimeLimit.map { duration in
      let (seconds, attoseconds) = duration.components
      return Int(seconds * 1_000 + attoseconds / 1_000_000_000_000_000)
    }
    self.init(
      version: version,
      categoriesPerMatch: categoriesPerMatch,
      questionsPerCategory: questionsPerCategory,
      standardTurns: standardTurns,
      maxSuddenDeathTurns: maxSuddenDeathTurns,
      baseWinHalfPoints: baseWinHalfPoints,
      adjacentWinHalfPoints: adjacentWinHalfPoints,
      farWinHalfPoints: farWinHalfPoints,
      missedTurnOpponentHalfPoints: missedTurnOpponentHalfPoints,
      samePickHalfPoints: samePickHalfPoints,
      turnTimeLimitMilliseconds: millis,
      enforceDialWindow: enforceDialWindow,
      forfeitAfterConsecutiveMisses: forfeitAfterConsecutiveMisses,
      targetHalfPoints: targetHalfPoints,
      autoPickOnTimeout: autoPickOnTimeout,
      fastForwardAutoPickThreshold: fastForwardAutoPickThreshold,
      useDualPartyScoring: useDualPartyScoring,
      unalignedWinHalfPoints: unalignedWinHalfPoints,
      personalMatchBonusHalfPoints: personalMatchBonusHalfPoints,
      partyMatchBonusHalfPoints: partyMatchBonusHalfPoints
    )
  }

  private enum CodingKeys: String, CodingKey {
    case version
    case categoriesPerMatch
    case questionsPerCategory
    case standardTurns
    case maxSuddenDeathTurns
    case baseWinHalfPoints
    case adjacentWinHalfPoints
    case farWinHalfPoints
    case missedTurnOpponentHalfPoints
    case samePickHalfPoints
    case turnTimeLimitMilliseconds
    case enforceDialWindow
    case forfeitAfterConsecutiveMisses
    case targetHalfPoints
    case autoPickOnTimeout
    case fastForwardAutoPickThreshold
    case useDualPartyScoring
    case unalignedWinHalfPoints
    case personalMatchBonusHalfPoints
    case partyMatchBonusHalfPoints
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self.version = try container.decode(Int.self, forKey: .version)
    self.categoriesPerMatch = try container.decode(Int.self, forKey: .categoriesPerMatch)
    self.questionsPerCategory = try container.decode(Int.self, forKey: .questionsPerCategory)
    self.standardTurns = try container.decode(Int.self, forKey: .standardTurns)
    self.maxSuddenDeathTurns = try container.decode(Int.self, forKey: .maxSuddenDeathTurns)
    self.baseWinHalfPoints = try container.decode(Int.self, forKey: .baseWinHalfPoints)
    self.adjacentWinHalfPoints = try container.decode(Int.self, forKey: .adjacentWinHalfPoints)
    self.farWinHalfPoints = try container.decode(Int.self, forKey: .farWinHalfPoints)
    self.missedTurnOpponentHalfPoints = try container.decode(
      Int.self, forKey: .missedTurnOpponentHalfPoints)
    self.samePickHalfPoints = try container.decode(Int.self, forKey: .samePickHalfPoints)
    self.turnTimeLimitMilliseconds = try container.decodeIfPresent(
      Int.self, forKey: .turnTimeLimitMilliseconds)
    self.enforceDialWindow = try container.decode(Bool.self, forKey: .enforceDialWindow)
    self.forfeitAfterConsecutiveMisses = try container.decodeIfPresent(
      Int.self, forKey: .forfeitAfterConsecutiveMisses)
    self.targetHalfPoints = try container.decodeIfPresent(Int.self, forKey: .targetHalfPoints)
    self.autoPickOnTimeout =
      try container.decodeIfPresent(Bool.self, forKey: .autoPickOnTimeout) ?? false
    self.fastForwardAutoPickThreshold = try container.decodeIfPresent(
      Int.self, forKey: .fastForwardAutoPickThreshold)
    self.useDualPartyScoring =
      try container.decodeIfPresent(Bool.self, forKey: .useDualPartyScoring) ?? false
    self.unalignedWinHalfPoints =
      try container.decodeIfPresent(Int.self, forKey: .unalignedWinHalfPoints) ?? 2
    self.personalMatchBonusHalfPoints =
      try container.decodeIfPresent(Int.self, forKey: .personalMatchBonusHalfPoints) ?? 2
    self.partyMatchBonusHalfPoints =
      try container.decodeIfPresent(Int.self, forKey: .partyMatchBonusHalfPoints) ?? 2
  }

  public static let legacyV3Offline = RuleSet(
    version: 3,
    categoriesPerMatch: 3,
    questionsPerCategory: 3,
    turnTimeLimitMilliseconds: nil,
    forfeitAfterConsecutiveMisses: nil,
    targetHalfPoints: nil,
    autoPickOnTimeout: false,
    fastForwardAutoPickThreshold: nil
  )

  public static let legacyV3Online = RuleSet(
    version: 3,
    categoriesPerMatch: 3,
    questionsPerCategory: 3,
    turnTimeLimitMilliseconds: 15_000,
    forfeitAfterConsecutiveMisses: 2,
    targetHalfPoints: nil,
    autoPickOnTimeout: false,
    fastForwardAutoPickThreshold: nil
  )

  public static let v4Offline = RuleSet(
    version: 4,
    categoriesPerMatch: 5,
    questionsPerCategory: 3,
    turnTimeLimitMilliseconds: nil,
    forfeitAfterConsecutiveMisses: nil,
    targetHalfPoints: 24,
    autoPickOnTimeout: true,
    fastForwardAutoPickThreshold: 2
  )

  public static let v4Online = RuleSet(
    version: 4,
    categoriesPerMatch: 5,
    questionsPerCategory: 3,
    turnTimeLimitMilliseconds: 20_000,
    forfeitAfterConsecutiveMisses: nil,
    targetHalfPoints: 24,
    autoPickOnTimeout: true,
    fastForwardAutoPickThreshold: 2
  )

  public static let v4PracticeTimed = RuleSet(
    version: 4,
    categoriesPerMatch: 5,
    questionsPerCategory: 3,
    turnTimeLimitMilliseconds: 20_000,
    forfeitAfterConsecutiveMisses: nil,
    targetHalfPoints: 24,
    autoPickOnTimeout: true,
    fastForwardAutoPickThreshold: 2
  )

  public static let v4PracticeAccessible = RuleSet(
    version: 4,
    categoriesPerMatch: 5,
    questionsPerCategory: 3,
    turnTimeLimitMilliseconds: 45_000,
    forfeitAfterConsecutiveMisses: nil,
    targetHalfPoints: 24,
    autoPickOnTimeout: true,
    fastForwardAutoPickThreshold: 2
  )

  public static let v5Offline = RuleSet(
    version: 5,
    categoriesPerMatch: 5,
    questionsPerCategory: 3,
    standardTurns: 15,
    maxSuddenDeathTurns: 3,
    missedTurnOpponentHalfPoints: 2,
    samePickHalfPoints: 0,
    turnTimeLimitMilliseconds: nil,
    forfeitAfterConsecutiveMisses: nil,
    targetHalfPoints: 30,
    autoPickOnTimeout: true,
    fastForwardAutoPickThreshold: 2,
    useDualPartyScoring: true,
    unalignedWinHalfPoints: 2,
    personalMatchBonusHalfPoints: 2,
    partyMatchBonusHalfPoints: 2
  )

  public static let v5Online = RuleSet(
    version: 5,
    categoriesPerMatch: 5,
    questionsPerCategory: 3,
    standardTurns: 15,
    maxSuddenDeathTurns: 3,
    missedTurnOpponentHalfPoints: 2,
    samePickHalfPoints: 0,
    turnTimeLimitMilliseconds: 20_000,
    forfeitAfterConsecutiveMisses: nil,
    targetHalfPoints: 30,
    autoPickOnTimeout: true,
    fastForwardAutoPickThreshold: 2,
    useDualPartyScoring: true,
    unalignedWinHalfPoints: 2,
    personalMatchBonusHalfPoints: 2,
    partyMatchBonusHalfPoints: 2
  )

  public static let v5PracticeTimed = RuleSet(
    version: 5,
    categoriesPerMatch: 5,
    questionsPerCategory: 3,
    standardTurns: 15,
    maxSuddenDeathTurns: 3,
    missedTurnOpponentHalfPoints: 2,
    samePickHalfPoints: 0,
    turnTimeLimitMilliseconds: 20_000,
    forfeitAfterConsecutiveMisses: nil,
    targetHalfPoints: 30,
    autoPickOnTimeout: true,
    fastForwardAutoPickThreshold: 2,
    useDualPartyScoring: true,
    unalignedWinHalfPoints: 2,
    personalMatchBonusHalfPoints: 2,
    partyMatchBonusHalfPoints: 2
  )

  public static let v5PracticeAccessible = RuleSet(
    version: 5,
    categoriesPerMatch: 5,
    questionsPerCategory: 3,
    standardTurns: 15,
    maxSuddenDeathTurns: 3,
    missedTurnOpponentHalfPoints: 2,
    samePickHalfPoints: 0,
    turnTimeLimitMilliseconds: 45_000,
    forfeitAfterConsecutiveMisses: nil,
    targetHalfPoints: 30,
    autoPickOnTimeout: true,
    fastForwardAutoPickThreshold: 2,
    useDualPartyScoring: true,
    unalignedWinHalfPoints: 2,
    personalMatchBonusHalfPoints: 2,
    partyMatchBonusHalfPoints: 2
  )

  public static let standardOffline = legacyV3Offline
  public static let standardOnline = legacyV3Online

  public var maxTotalTurns: Int {
    standardTurns + maxSuddenDeathTurns
  }
}
