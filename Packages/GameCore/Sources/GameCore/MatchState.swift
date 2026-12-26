public enum PlayerSeat: String, CaseIterable, Codable, Hashable, Sendable {
  case playerOne
  case playerTwo

  public var opponent: PlayerSeat {
    switch self {
    case .playerOne: .playerTwo
    case .playerTwo: .playerOne
    }
  }
}

public enum MatchOutcome: Codable, Hashable, Sendable {
  case winner(PlayerSeat)
  case draw
}

public enum MatchPhase: Codable, Hashable, Sendable {
  case awaitingMoves(turnIndex: Int, isSuddenDeath: Bool)
  case finished(MatchOutcome)
}

public struct TurnResolution: Codable, Hashable, Sendable {
  public let turnIndex: Int
  public let isSuddenDeath: Bool
  public let prompt: DebatePrompt?
  public let p1Move: Ideology?
  public let p2Move: Ideology?
  public let p1DeltaHalfPoints: Int
  public let p2DeltaHalfPoints: Int
  public let p1TotalHalfPoints: Int
  public let p2TotalHalfPoints: Int

  public init(
    turnIndex: Int,
    isSuddenDeath: Bool,
    prompt: DebatePrompt?,
    p1Move: Ideology?,
    p2Move: Ideology?,
    p1DeltaHalfPoints: Int,
    p2DeltaHalfPoints: Int,
    p1TotalHalfPoints: Int,
    p2TotalHalfPoints: Int
  ) {
    self.turnIndex = turnIndex
    self.isSuddenDeath = isSuddenDeath
    self.prompt = prompt
    self.p1Move = p1Move
    self.p2Move = p2Move
    self.p1DeltaHalfPoints = p1DeltaHalfPoints
    self.p2DeltaHalfPoints = p2DeltaHalfPoints
    self.p1TotalHalfPoints = p1TotalHalfPoints
    self.p2TotalHalfPoints = p2TotalHalfPoints
  }
}

public struct PlayerVisibleMatchState: Codable, Hashable, Sendable {
  public let seat: PlayerSeat
  public let myBase: Ideology
  public let opponentBase: Ideology
  public let myHalfPoints: Int
  public let opponentHalfPoints: Int
  public let phase: MatchPhase
  public let currentPrompt: DebatePrompt?
  public let myPendingMove: Ideology?
  public let opponentHasSubmitted: Bool
  public let history: [TurnResolution]

  public init(
    seat: PlayerSeat,
    myBase: Ideology,
    opponentBase: Ideology,
    myHalfPoints: Int,
    opponentHalfPoints: Int,
    phase: MatchPhase,
    currentPrompt: DebatePrompt?,
    myPendingMove: Ideology?,
    opponentHasSubmitted: Bool,
    history: [TurnResolution]
  ) {
    self.seat = seat
    self.myBase = myBase
    self.opponentBase = opponentBase
    self.myHalfPoints = myHalfPoints
    self.opponentHalfPoints = opponentHalfPoints
    self.phase = phase
    self.currentPrompt = currentPrompt
    self.myPendingMove = myPendingMove
    self.opponentHasSubmitted = opponentHasSubmitted
    self.history = history
  }
}

public struct MatchState: Codable, Hashable, Sendable {
  public let p1Base: Ideology
  public let p2Base: Ideology
  public let rules: RuleSet
  public let prompts: [DebatePrompt]
  public internal(set) var p1HalfPoints: Int
  public internal(set) var p2HalfPoints: Int
  public internal(set) var phase: MatchPhase
  public internal(set) var pendingP1Move: Ideology?
  public internal(set) var pendingP2Move: Ideology?
  public internal(set) var history: [TurnResolution]

  public init(
    p1Base: Ideology,
    p2Base: Ideology,
    rules: RuleSet = RuleSet(),
    prompts: [DebatePrompt] = []
  ) {
    self.p1Base = p1Base
    self.p2Base = p2Base
    self.rules = rules
    self.prompts = prompts
    self.p1HalfPoints = 0
    self.p2HalfPoints = 0
    self.phase = .awaitingMoves(turnIndex: 0, isSuddenDeath: false)
    self.pendingP1Move = nil
    self.pendingP2Move = nil
    self.history = []
  }

  public var currentTurnIndex: Int? {
    if case .awaitingMoves(let turnIndex, _) = phase {
      return turnIndex
    }
    return nil
  }

  public var isFinished: Bool {
    if case .finished = phase {
      return true
    }
    return false
  }

  public var currentPrompt: DebatePrompt? {
    guard let turnIndex = currentTurnIndex, prompts.indices.contains(turnIndex) else {
      return nil
    }
    return prompts[turnIndex]
  }

  public func visibleState(for seat: PlayerSeat) -> PlayerVisibleMatchState {
    switch seat {
    case .playerOne:
      PlayerVisibleMatchState(
        seat: seat,
        myBase: p1Base,
        opponentBase: p2Base,
        myHalfPoints: p1HalfPoints,
        opponentHalfPoints: p2HalfPoints,
        phase: phase,
        currentPrompt: currentPrompt,
        myPendingMove: pendingP1Move,
        opponentHasSubmitted: pendingP2Move != nil,
        history: history
      )
    case .playerTwo:
      PlayerVisibleMatchState(
        seat: seat,
        myBase: p2Base,
        opponentBase: p1Base,
        myHalfPoints: p2HalfPoints,
        opponentHalfPoints: p1HalfPoints,
        phase: phase,
        currentPrompt: currentPrompt,
        myPendingMove: pendingP2Move,
        opponentHasSubmitted: pendingP1Move != nil,
        history: history
      )
    }
  }

  public static func start(
    p1Base: Ideology,
    p2Base: Ideology,
    rules: RuleSet = RuleSet(),
    using rng: inout some RandomNumberGenerator,
    promptPool: [DebatePrompt] = DebatePrompts.all
  ) -> MatchState {
    let drawn = DebatePrompts.draw(
      count: rules.maxTotalTurns,
      using: &rng,
      from: promptPool
    )
    return MatchState(p1Base: p1Base, p2Base: p2Base, rules: rules, prompts: drawn)
  }
}
