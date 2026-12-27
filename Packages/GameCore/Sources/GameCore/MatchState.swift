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

/// A turn winner as seen from one seat.
public enum RelativeWinner: String, Codable, Hashable, Sendable {
  case you
  case opponent
  case none
}

/// A match outcome as seen from one seat.
public enum VisibleMatchOutcome: String, Codable, Hashable, Sendable {
  case youWon
  case opponentWon
  case draw
}

public enum VisibleMatchPhase: Codable, Hashable, Sendable {
  case awaitingMoves(turnIndex: Int, isSuddenDeath: Bool)
  case finished(VisibleMatchOutcome)
}

/// A resolved turn expressed as `you` and `opponent`, so clients never map seats themselves.
public struct VisibleTurnResolution: Codable, Hashable, Sendable {
  public let turnIndex: Int
  public let isSuddenDeath: Bool
  public let prompt: DebatePrompt?
  public let yourMove: Ideology?
  public let opponentMove: Ideology?
  public let yourDeltaHalfPoints: Int
  public let opponentDeltaHalfPoints: Int
  public let yourTotalHalfPoints: Int
  public let opponentTotalHalfPoints: Int
  public let winner: RelativeWinner

  public init(
    turnIndex: Int,
    isSuddenDeath: Bool,
    prompt: DebatePrompt?,
    yourMove: Ideology?,
    opponentMove: Ideology?,
    yourDeltaHalfPoints: Int,
    opponentDeltaHalfPoints: Int,
    yourTotalHalfPoints: Int,
    opponentTotalHalfPoints: Int
  ) {
    self.turnIndex = turnIndex
    self.isSuddenDeath = isSuddenDeath
    self.prompt = prompt
    self.yourMove = yourMove
    self.opponentMove = opponentMove
    self.yourDeltaHalfPoints = yourDeltaHalfPoints
    self.opponentDeltaHalfPoints = opponentDeltaHalfPoints
    self.yourTotalHalfPoints = yourTotalHalfPoints
    self.opponentTotalHalfPoints = opponentTotalHalfPoints
    self.winner =
      if yourDeltaHalfPoints > opponentDeltaHalfPoints {
        .you
      } else if opponentDeltaHalfPoints > yourDeltaHalfPoints {
        .opponent
      } else {
        .none
      }
  }
}

extension TurnResolution {
  public func visible(for seat: PlayerSeat) -> VisibleTurnResolution {
    let isPlayerOne = seat == .playerOne
    return VisibleTurnResolution(
      turnIndex: turnIndex,
      isSuddenDeath: isSuddenDeath,
      prompt: prompt,
      yourMove: isPlayerOne ? p1Move : p2Move,
      opponentMove: isPlayerOne ? p2Move : p1Move,
      yourDeltaHalfPoints: isPlayerOne ? p1DeltaHalfPoints : p2DeltaHalfPoints,
      opponentDeltaHalfPoints: isPlayerOne ? p2DeltaHalfPoints : p1DeltaHalfPoints,
      yourTotalHalfPoints: isPlayerOne ? p1TotalHalfPoints : p2TotalHalfPoints,
      opponentTotalHalfPoints: isPlayerOne ? p2TotalHalfPoints : p1TotalHalfPoints
    )
  }
}

extension MatchPhase {
  public func visible(for seat: PlayerSeat) -> VisibleMatchPhase {
    switch self {
    case .awaitingMoves(let turnIndex, let isSuddenDeath):
      .awaitingMoves(turnIndex: turnIndex, isSuddenDeath: isSuddenDeath)
    case .finished(.winner(let winner)):
      .finished(winner == seat ? .youWon : .opponentWon)
    case .finished(.draw):
      .finished(.draw)
    }
  }
}

public struct PlayerVisibleMatchState: Codable, Hashable, Sendable {
  public let seat: PlayerSeat
  public let myBase: Ideology
  public let opponentBase: Ideology
  public let myHalfPoints: Int
  public let opponentHalfPoints: Int
  public let phase: VisibleMatchPhase
  public let currentPrompt: DebatePrompt?
  public let myPendingMove: Ideology?
  public let opponentHasSubmitted: Bool
  public let history: [VisibleTurnResolution]

  public var isFinished: Bool {
    if case .finished = phase {
      return true
    }
    return false
  }

  public init(
    seat: PlayerSeat,
    myBase: Ideology,
    opponentBase: Ideology,
    myHalfPoints: Int,
    opponentHalfPoints: Int,
    phase: VisibleMatchPhase,
    currentPrompt: DebatePrompt?,
    myPendingMove: Ideology?,
    opponentHasSubmitted: Bool,
    history: [VisibleTurnResolution]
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
        phase: phase.visible(for: seat),
        currentPrompt: currentPrompt,
        myPendingMove: pendingP1Move,
        opponentHasSubmitted: pendingP2Move != nil,
        history: history.map { $0.visible(for: seat) }
      )
    case .playerTwo:
      PlayerVisibleMatchState(
        seat: seat,
        myBase: p2Base,
        opponentBase: p1Base,
        myHalfPoints: p2HalfPoints,
        opponentHalfPoints: p1HalfPoints,
        phase: phase.visible(for: seat),
        currentPrompt: currentPrompt,
        myPendingMove: pendingP2Move,
        opponentHasSubmitted: pendingP1Move != nil,
        history: history.map { $0.visible(for: seat) }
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
