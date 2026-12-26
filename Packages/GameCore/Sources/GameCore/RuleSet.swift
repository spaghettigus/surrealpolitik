public struct RuleSet: Codable, Hashable, Sendable {
  public let standardTurns: Int
  public let maxSuddenDeathTurns: Int
  public let baseWinHalfPoints: Int
  public let adjacentWinHalfPoints: Int
  public let farWinHalfPoints: Int
  public let missedTurnOpponentHalfPoints: Int
  public let samePickHalfPoints: Int
  public let turnTimeLimit: Duration?

  public init(
    standardTurns: Int = 5,
    maxSuddenDeathTurns: Int = 3,
    baseWinHalfPoints: Int = 4,
    adjacentWinHalfPoints: Int = 2,
    farWinHalfPoints: Int = 1,
    missedTurnOpponentHalfPoints: Int = 2,
    samePickHalfPoints: Int = 0,
    turnTimeLimit: Duration? = nil
  ) {
    self.standardTurns = standardTurns
    self.maxSuddenDeathTurns = maxSuddenDeathTurns
    self.baseWinHalfPoints = baseWinHalfPoints
    self.adjacentWinHalfPoints = adjacentWinHalfPoints
    self.farWinHalfPoints = farWinHalfPoints
    self.missedTurnOpponentHalfPoints = missedTurnOpponentHalfPoints
    self.samePickHalfPoints = samePickHalfPoints
    self.turnTimeLimit = turnTimeLimit
  }

  public static let standardOffline = RuleSet(turnTimeLimit: nil)
  public static let standardOnline = RuleSet(turnTimeLimit: .seconds(15))

  public var maxTotalTurns: Int {
    standardTurns + maxSuddenDeathTurns
  }
}
