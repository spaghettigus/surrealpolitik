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

public enum MatchEndReason: String, Codable, Hashable, Sendable {
  case completed
  case forfeitQuit
  case forfeitMissedTurns
  case doubleForfeit
}

public enum MatchPhase: Codable, Hashable, Sendable {
  case awaitingMoves(turnIndex: Int, isSuddenDeath: Bool)
  case finished(MatchOutcome)
}

public struct TurnResolution: Codable, Hashable, Sendable {
  public let turnIndex: Int
  public let isSuddenDeath: Bool
  public let category: TopicCategory
  public let prompt: DebatePrompt?
  public let p1Base: Ideology
  public let p2Base: Ideology
  public let p1Move: Ideology?
  public let p2Move: Ideology?
  public let p1AnchorAfter: Ideology
  public let p2AnchorAfter: Ideology
  public let p1DeltaHalfPoints: Int
  public let p2DeltaHalfPoints: Int
  public let p1TotalHalfPoints: Int
  public let p2TotalHalfPoints: Int

  public init(
    turnIndex: Int,
    isSuddenDeath: Bool,
    category: TopicCategory,
    prompt: DebatePrompt?,
    p1Base: Ideology,
    p2Base: Ideology,
    p1Move: Ideology?,
    p2Move: Ideology?,
    p1AnchorAfter: Ideology,
    p2AnchorAfter: Ideology,
    p1DeltaHalfPoints: Int,
    p2DeltaHalfPoints: Int,
    p1TotalHalfPoints: Int,
    p2TotalHalfPoints: Int
  ) {
    self.turnIndex = turnIndex
    self.isSuddenDeath = isSuddenDeath
    self.category = category
    self.prompt = prompt
    self.p1Base = p1Base
    self.p2Base = p2Base
    self.p1Move = p1Move
    self.p2Move = p2Move
    self.p1AnchorAfter = p1AnchorAfter
    self.p2AnchorAfter = p2AnchorAfter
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
  public let category: TopicCategory
  public let prompt: DebatePrompt?
  public let yourBase: Ideology
  public let opponentBase: Ideology
  public let yourMove: Ideology?
  public let opponentMove: Ideology?
  public let yourAnchorAfter: Ideology
  public let opponentAnchorAfter: Ideology
  public let yourDeltaHalfPoints: Int
  public let opponentDeltaHalfPoints: Int
  public let yourTotalHalfPoints: Int
  public let opponentTotalHalfPoints: Int
  public let winner: RelativeWinner

  public init(
    turnIndex: Int,
    isSuddenDeath: Bool,
    category: TopicCategory,
    prompt: DebatePrompt?,
    yourBase: Ideology,
    opponentBase: Ideology,
    yourMove: Ideology?,
    opponentMove: Ideology?,
    yourAnchorAfter: Ideology,
    opponentAnchorAfter: Ideology,
    yourDeltaHalfPoints: Int,
    opponentDeltaHalfPoints: Int,
    yourTotalHalfPoints: Int,
    opponentTotalHalfPoints: Int
  ) {
    self.turnIndex = turnIndex
    self.isSuddenDeath = isSuddenDeath
    self.category = category
    self.prompt = prompt
    self.yourBase = yourBase
    self.opponentBase = opponentBase
    self.yourMove = yourMove
    self.opponentMove = opponentMove
    self.yourAnchorAfter = yourAnchorAfter
    self.opponentAnchorAfter = opponentAnchorAfter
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
      category: category,
      prompt: prompt,
      yourBase: isPlayerOne ? p1Base : p2Base,
      opponentBase: isPlayerOne ? p2Base : p1Base,
      yourMove: isPlayerOne ? p1Move : p2Move,
      opponentMove: isPlayerOne ? p2Move : p1Move,
      yourAnchorAfter: isPlayerOne ? p1AnchorAfter : p2AnchorAfter,
      opponentAnchorAfter: isPlayerOne ? p2AnchorAfter : p1AnchorAfter,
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
  public let myBases: CategoryBaseProfile
  public let opponentBases: CategoryBaseProfile
  public let myAnchor: Ideology
  public let opponentAnchor: Ideology
  public let myAvailableOptions: [Ideology]
  public let opponentAvailableOptions: [Ideology]
  public let currentCategory: TopicCategory
  public let schedule: TopicSchedule
  public let myHalfPoints: Int
  public let opponentHalfPoints: Int
  public let phase: VisibleMatchPhase
  public let currentPrompt: DebatePrompt?
  public let myPendingMove: Ideology?
  public let opponentHasSubmitted: Bool
  public let history: [VisibleTurnResolution]
  public let myConsecutiveMisses: Int
  public let opponentConsecutiveMisses: Int
  public let endReason: MatchEndReason?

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
    myBases: CategoryBaseProfile,
    opponentBases: CategoryBaseProfile,
    myAnchor: Ideology,
    opponentAnchor: Ideology,
    myAvailableOptions: [Ideology],
    opponentAvailableOptions: [Ideology],
    currentCategory: TopicCategory,
    schedule: TopicSchedule,
    myHalfPoints: Int,
    opponentHalfPoints: Int,
    phase: VisibleMatchPhase,
    currentPrompt: DebatePrompt?,
    myPendingMove: Ideology?,
    opponentHasSubmitted: Bool,
    history: [VisibleTurnResolution],
    myConsecutiveMisses: Int = 0,
    opponentConsecutiveMisses: Int = 0,
    endReason: MatchEndReason? = nil
  ) {
    self.seat = seat
    self.myBase = myBase
    self.opponentBase = opponentBase
    self.myBases = myBases
    self.opponentBases = opponentBases
    self.myAnchor = myAnchor
    self.opponentAnchor = opponentAnchor
    self.myAvailableOptions = myAvailableOptions
    self.opponentAvailableOptions = opponentAvailableOptions
    self.currentCategory = currentCategory
    self.schedule = schedule
    self.myHalfPoints = myHalfPoints
    self.opponentHalfPoints = opponentHalfPoints
    self.phase = phase
    self.currentPrompt = currentPrompt
    self.myPendingMove = myPendingMove
    self.opponentHasSubmitted = opponentHasSubmitted
    self.history = history
    self.myConsecutiveMisses = myConsecutiveMisses
    self.opponentConsecutiveMisses = opponentConsecutiveMisses
    self.endReason = endReason
  }
}

public struct MatchState: Codable, Hashable, Sendable {
  public let p1Bases: CategoryBaseProfile
  public let p2Bases: CategoryBaseProfile
  public let rules: RuleSet
  public let schedule: TopicSchedule
  public internal(set) var p1Anchor: Ideology
  public internal(set) var p2Anchor: Ideology
  public internal(set) var p1HalfPoints: Int
  public internal(set) var p2HalfPoints: Int
  public internal(set) var phase: MatchPhase
  public internal(set) var pendingP1Move: Ideology?
  public internal(set) var pendingP2Move: Ideology?
  public internal(set) var history: [TurnResolution]
  public internal(set) var endReason: MatchEndReason?
  public internal(set) var forfeitedBy: PlayerSeat?
  public internal(set) var p1ConsecutiveMisses: Int
  public internal(set) var p2ConsecutiveMisses: Int

  public init(
    p1Bases: CategoryBaseProfile,
    p2Bases: CategoryBaseProfile,
    rules: RuleSet = RuleSet(),
    schedule: TopicSchedule,
    p1StartingAnchor: Ideology? = nil,
    p2StartingAnchor: Ideology? = nil
  ) {
    let firstCategory = schedule.category(forTurn: 0)
    self.p1Bases = p1Bases
    self.p2Bases = p2Bases
    self.rules = rules
    self.schedule = schedule
    self.p1Anchor = p1StartingAnchor ?? p1Bases.base(for: firstCategory)
    self.p2Anchor = p2StartingAnchor ?? p2Bases.base(for: firstCategory)
    self.p1HalfPoints = 0
    self.p2HalfPoints = 0
    self.phase = .awaitingMoves(turnIndex: 0, isSuddenDeath: false)
    self.pendingP1Move = nil
    self.pendingP2Move = nil
    self.history = []
    self.endReason = nil
    self.forfeitedBy = nil
    self.p1ConsecutiveMisses = 0
    self.p2ConsecutiveMisses = 0
  }

  public init(
    p1Base: Ideology,
    p2Base: Ideology,
    rules: RuleSet = RuleSet(),
    prompts: [DebatePrompt] = []
  ) {
    let category = prompts.first?.category ?? .monetarySurrealism
    let standardCount = max(0, rules.standardTurns)
    let standardPrompts = Array(prompts.prefix(standardCount))
    let suddenDeathPrompts =
      prompts.count > standardCount ? Array(prompts.dropFirst(standardCount)) : []
    let schedule = TopicSchedule(
      blocks: [TopicBlock(category: category, prompts: standardPrompts)],
      suddenDeathCategory: category,
      suddenDeathPrompts: suddenDeathPrompts
    )
    self.init(
      p1Bases: .uniform(p1Base),
      p2Bases: .uniform(p2Base),
      rules: rules,
      schedule: schedule,
      p1StartingAnchor: p1Base,
      p2StartingAnchor: p2Base
    )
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

  public var currentCategory: TopicCategory {
    if case .awaitingMoves(let turnIndex, let isSuddenDeath) = phase {
      return schedule.category(forTurn: turnIndex, isSuddenDeath: isSuddenDeath)
    }
    if let last = history.last {
      return last.category
    }
    return schedule.category(forTurn: 0, isSuddenDeath: false)
  }

  public var currentP1Base: Ideology {
    p1Bases.base(for: currentCategory)
  }

  public var currentP2Base: Ideology {
    p2Bases.base(for: currentCategory)
  }

  public var p1Base: Ideology {
    currentP1Base
  }

  public var p2Base: Ideology {
    currentP2Base
  }

  public var prompts: [DebatePrompt] {
    schedule.allStandardPrompts + schedule.suddenDeathPrompts
  }

  public var currentPrompt: DebatePrompt? {
    guard case .awaitingMoves(let turnIndex, let isSuddenDeath) = phase else {
      return nil
    }
    return schedule.prompt(
      forTurn: turnIndex,
      isSuddenDeath: isSuddenDeath,
      standardTurns: rules.standardTurns
    )
  }

  public func anchor(for seat: PlayerSeat) -> Ideology {
    switch seat {
    case .playerOne: p1Anchor
    case .playerTwo: p2Anchor
    }
  }

  public func consecutiveMisses(for seat: PlayerSeat) -> Int {
    switch seat {
    case .playerOne: p1ConsecutiveMisses
    case .playerTwo: p2ConsecutiveMisses
    }
  }

  public func availableOptions(for seat: PlayerSeat) -> [Ideology] {
    if rules.enforceDialWindow {
      return anchor(for: seat).availableDialOptions
    }
    return Ideology.allCases
  }

  public func visibleState(for seat: PlayerSeat) -> PlayerVisibleMatchState {
    switch seat {
    case .playerOne:
      PlayerVisibleMatchState(
        seat: seat,
        myBase: currentP1Base,
        opponentBase: currentP2Base,
        myBases: p1Bases,
        opponentBases: p2Bases,
        myAnchor: p1Anchor,
        opponentAnchor: p2Anchor,
        myAvailableOptions: availableOptions(for: .playerOne),
        opponentAvailableOptions: availableOptions(for: .playerTwo),
        currentCategory: currentCategory,
        schedule: schedule,
        myHalfPoints: p1HalfPoints,
        opponentHalfPoints: p2HalfPoints,
        phase: phase.visible(for: seat),
        currentPrompt: currentPrompt,
        myPendingMove: pendingP1Move,
        opponentHasSubmitted: pendingP2Move != nil,
        history: history.map { $0.visible(for: seat) },
        myConsecutiveMisses: p1ConsecutiveMisses,
        opponentConsecutiveMisses: p2ConsecutiveMisses,
        endReason: endReason
      )
    case .playerTwo:
      PlayerVisibleMatchState(
        seat: seat,
        myBase: currentP2Base,
        opponentBase: currentP1Base,
        myBases: p2Bases,
        opponentBases: p1Bases,
        myAnchor: p2Anchor,
        opponentAnchor: p1Anchor,
        myAvailableOptions: availableOptions(for: .playerTwo),
        opponentAvailableOptions: availableOptions(for: .playerOne),
        currentCategory: currentCategory,
        schedule: schedule,
        myHalfPoints: p2HalfPoints,
        opponentHalfPoints: p1HalfPoints,
        phase: phase.visible(for: seat),
        currentPrompt: currentPrompt,
        myPendingMove: pendingP2Move,
        opponentHasSubmitted: pendingP1Move != nil,
        history: history.map { $0.visible(for: seat) },
        myConsecutiveMisses: p2ConsecutiveMisses,
        opponentConsecutiveMisses: p1ConsecutiveMisses,
        endReason: endReason
      )
    }
  }

  public static func start(
    p1Bases: CategoryBaseProfile,
    p2Bases: CategoryBaseProfile,
    rules: RuleSet = RuleSet(),
    using rng: inout some RandomNumberGenerator,
    promptPool: [DebatePrompt] = DebatePrompts.all
  ) -> MatchState {
    let schedule = DebatePrompts.drawSchedule(
      categoriesCount: rules.categoriesPerMatch,
      questionsPerCategory: rules.questionsPerCategory,
      totalStandardTurns: rules.standardTurns,
      suddenDeathTurns: rules.maxSuddenDeathTurns,
      using: &rng,
      from: promptPool
    )
    return MatchState(
      p1Bases: p1Bases,
      p2Bases: p2Bases,
      rules: rules,
      schedule: schedule
    )
  }

  public static func start(
    p1Base: Ideology,
    p2Base: Ideology,
    rules: RuleSet = RuleSet(),
    using rng: inout some RandomNumberGenerator,
    promptPool: [DebatePrompt] = DebatePrompts.all
  ) -> MatchState {
    start(
      p1Bases: .uniform(p1Base),
      p2Bases: .uniform(p2Base),
      rules: rules,
      using: &rng,
      promptPool: promptPool
    )
  }
}
