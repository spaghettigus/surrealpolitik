public struct RuleSet: Codable, Hashable, Sendable {
  public static let currentVersion: Int = 3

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
    forfeitAfterConsecutiveMisses: Int? = nil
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
    forfeitAfterConsecutiveMisses: Int? = nil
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
      forfeitAfterConsecutiveMisses: forfeitAfterConsecutiveMisses
    )
  }

  public static let standardOffline = RuleSet(
    turnTimeLimitMilliseconds: nil, forfeitAfterConsecutiveMisses: nil)
  public static let standardOnline = RuleSet(
    turnTimeLimitMilliseconds: 15_000, forfeitAfterConsecutiveMisses: 2)

  public var maxTotalTurns: Int {
    standardTurns + maxSuddenDeathTurns
  }
}
