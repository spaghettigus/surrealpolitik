public enum RematchStage: String, CaseIterable, Codable, Hashable, Sendable {
  case opening
  case doubleDown
  case realpolitik

  public var gameNumber: Int {
    switch self {
    case .opening: 1
    case .doubleDown: 2
    case .realpolitik: 3
    }
  }

  public var stakesMultiplier: Int {
    switch self {
    case .opening: 1
    case .doubleDown: 2
    case .realpolitik: 3
    }
  }

  public var title: String {
    switch self {
    case .opening: "Opening Debate"
    case .doubleDown: "DOUBLE DOWN"
    case .realpolitik: "REALPOLITIK"
    }
  }

  public var subtitle: String {
    switch self {
    case .opening: "1× Stakes"
    case .doubleDown: "2× Stakes · Fresh Topics"
    case .realpolitik: "3× Winner Take All!"
    }
  }
}

public struct VisibleRematchSeries: Codable, Hashable, Sendable {
  public let seriesId: String
  public let stage: RematchStage
  public let gameNumber: Int
  public let stakesMultiplier: Int
  public let yourWins: Int
  public let opponentWins: Int
  public let draws: Int
  public let nextAvailableStage: RematchStage?

  public init(
    seriesId: String,
    stage: RematchStage,
    gameNumber: Int,
    stakesMultiplier: Int,
    yourWins: Int,
    opponentWins: Int,
    draws: Int,
    nextAvailableStage: RematchStage?
  ) {
    self.seriesId = seriesId
    self.stage = stage
    self.gameNumber = gameNumber
    self.stakesMultiplier = stakesMultiplier
    self.yourWins = yourWins
    self.opponentWins = opponentWins
    self.draws = draws
    self.nextAvailableStage = nextAvailableStage
  }
}

public struct RematchSeriesState: Codable, Hashable, Sendable {
  public let seriesId: String
  public let gameNumber: Int
  public let p1Wins: Int
  public let p2Wins: Int
  public let draws: Int
  public let usedPromptIds: [String]
  public let lastGameCategories: [TopicCategory]

  public var stage: RematchStage {
    switch gameNumber {
    case ...1: .opening
    case 2: .doubleDown
    default: .realpolitik
    }
  }

  public var stakesMultiplier: Int {
    stage.stakesMultiplier
  }

  public init(
    seriesId: String,
    gameNumber: Int = 1,
    p1Wins: Int = 0,
    p2Wins: Int = 0,
    draws: Int = 0,
    usedPromptIds: [String] = [],
    lastGameCategories: [TopicCategory] = []
  ) {
    self.seriesId = seriesId
    self.gameNumber = min(max(gameNumber, 1), 3)
    self.p1Wins = p1Wins
    self.p2Wins = p2Wins
    self.draws = draws
    self.usedPromptIds = usedPromptIds
    self.lastGameCategories = lastGameCategories
  }

  private enum CodingKeys: String, CodingKey {
    case seriesId
    case gameNumber
    case p1Wins
    case p2Wins
    case draws
    case usedPromptIds
    case lastGameCategories
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self.seriesId = try container.decode(String.self, forKey: .seriesId)
    let rawGameNumber = try container.decode(Int.self, forKey: .gameNumber)
    self.gameNumber = min(max(rawGameNumber, 1), 3)
    self.p1Wins = try container.decode(Int.self, forKey: .p1Wins)
    self.p2Wins = try container.decode(Int.self, forKey: .p2Wins)
    self.draws = try container.decode(Int.self, forKey: .draws)
    self.usedPromptIds = try container.decode([String].self, forKey: .usedPromptIds)
    self.lastGameCategories =
      try container.decodeIfPresent([TopicCategory].self, forKey: .lastGameCategories) ?? []
  }

  public static func start(seriesId: String) -> RematchSeriesState {
    RematchSeriesState(seriesId: seriesId)
  }

  public func nextAvailableStage(
    after outcome: MatchOutcome,
    endReason: MatchEndReason,
    isComputerMatch: Bool,
    allowPracticeRematch: Bool = false
  ) -> RematchStage? {
    guard endReason == .completed else { return nil }
    if isComputerMatch && !allowPracticeRematch {
      return nil
    }
    guard gameNumber < 3 else { return nil }

    var nextP1Wins = p1Wins
    var nextP2Wins = p2Wins
    switch outcome {
    case .winner(.playerOne):
      nextP1Wins += 1
    case .winner(.playerTwo):
      nextP2Wins += 1
    case .draw:
      break
    }

    if gameNumber == 1 {
      return .doubleDown
    }
    if gameNumber == 2 {
      return (nextP1Wins == 1 && nextP2Wins == 1) ? .realpolitik : nil
    }
    return nil
  }

  public func advancing(
    after outcome: MatchOutcome,
    endReason: MatchEndReason,
    playedPromptIds: [String],
    playedCategories: [TopicCategory] = [],
    isComputerMatch: Bool = false,
    allowPracticeRematch: Bool = false
  ) -> RematchSeriesState? {
    guard
      let nextStage = nextAvailableStage(
        after: outcome,
        endReason: endReason,
        isComputerMatch: isComputerMatch,
        allowPracticeRematch: allowPracticeRematch
      )
    else {
      return nil
    }

    var nextP1Wins = p1Wins
    var nextP2Wins = p2Wins
    var nextDraws = draws
    switch outcome {
    case .winner(.playerOne):
      nextP1Wins += 1
    case .winner(.playerTwo):
      nextP2Wins += 1
    case .draw:
      nextDraws += 1
    }

    var combinedPrompts = usedPromptIds
    var seen = Set(usedPromptIds)
    for id in playedPromptIds where !seen.contains(id) {
      seen.insert(id)
      combinedPrompts.append(id)
    }

    return RematchSeriesState(
      seriesId: seriesId,
      gameNumber: nextStage.gameNumber,
      p1Wins: nextP1Wins,
      p2Wins: nextP2Wins,
      draws: nextDraws,
      usedPromptIds: combinedPrompts,
      lastGameCategories: playedCategories
    )
  }

  public func visible(
    for seat: PlayerSeat,
    nextStage: RematchStage? = nil
  ) -> VisibleRematchSeries {
    let isPlayerOne = seat == .playerOne
    return VisibleRematchSeries(
      seriesId: seriesId,
      stage: stage,
      gameNumber: gameNumber,
      stakesMultiplier: stakesMultiplier,
      yourWins: isPlayerOne ? p1Wins : p2Wins,
      opponentWins: isPlayerOne ? p2Wins : p1Wins,
      draws: draws,
      nextAvailableStage: nextStage
    )
  }
}
