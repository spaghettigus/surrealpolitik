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
  public let p1IsAutoPick: Bool
  public let p2IsAutoPick: Bool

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
    p2TotalHalfPoints: Int,
    p1IsAutoPick: Bool = false,
    p2IsAutoPick: Bool = false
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
    self.p1IsAutoPick = p1IsAutoPick
    self.p2IsAutoPick = p2IsAutoPick
  }

  private enum CodingKeys: String, CodingKey {
    case turnIndex
    case isSuddenDeath
    case category
    case prompt
    case p1Base
    case p2Base
    case p1Move
    case p2Move
    case p1AnchorAfter
    case p2AnchorAfter
    case p1DeltaHalfPoints
    case p2DeltaHalfPoints
    case p1TotalHalfPoints
    case p2TotalHalfPoints
    case p1IsAutoPick
    case p2IsAutoPick
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self.turnIndex = try container.decode(Int.self, forKey: .turnIndex)
    self.isSuddenDeath = try container.decode(Bool.self, forKey: .isSuddenDeath)
    self.category = try container.decode(TopicCategory.self, forKey: .category)
    self.prompt = try container.decodeIfPresent(DebatePrompt.self, forKey: .prompt)
    self.p1Base = try container.decode(Ideology.self, forKey: .p1Base)
    self.p2Base = try container.decode(Ideology.self, forKey: .p2Base)
    self.p1Move = try container.decodeIfPresent(Ideology.self, forKey: .p1Move)
    self.p2Move = try container.decodeIfPresent(Ideology.self, forKey: .p2Move)
    self.p1AnchorAfter = try container.decode(Ideology.self, forKey: .p1AnchorAfter)
    self.p2AnchorAfter = try container.decode(Ideology.self, forKey: .p2AnchorAfter)
    self.p1DeltaHalfPoints = try container.decode(Int.self, forKey: .p1DeltaHalfPoints)
    self.p2DeltaHalfPoints = try container.decode(Int.self, forKey: .p2DeltaHalfPoints)
    self.p1TotalHalfPoints = try container.decode(Int.self, forKey: .p1TotalHalfPoints)
    self.p2TotalHalfPoints = try container.decode(Int.self, forKey: .p2TotalHalfPoints)
    self.p1IsAutoPick = try container.decodeIfPresent(Bool.self, forKey: .p1IsAutoPick) ?? false
    self.p2IsAutoPick = try container.decodeIfPresent(Bool.self, forKey: .p2IsAutoPick) ?? false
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
  public let yourMoveWasAutoPick: Bool
  public let opponentMoveWasAutoPick: Bool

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
    opponentTotalHalfPoints: Int,
    yourMoveWasAutoPick: Bool = false,
    opponentMoveWasAutoPick: Bool = false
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
    self.yourMoveWasAutoPick = yourMoveWasAutoPick
    self.opponentMoveWasAutoPick = opponentMoveWasAutoPick
  }

  private enum CodingKeys: String, CodingKey {
    case turnIndex
    case isSuddenDeath
    case category
    case prompt
    case yourBase
    case opponentBase
    case yourMove
    case opponentMove
    case yourAnchorAfter
    case opponentAnchorAfter
    case yourDeltaHalfPoints
    case opponentDeltaHalfPoints
    case yourTotalHalfPoints
    case opponentTotalHalfPoints
    case winner
    case yourMoveWasAutoPick
    case opponentMoveWasAutoPick
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self.turnIndex = try container.decode(Int.self, forKey: .turnIndex)
    self.isSuddenDeath = try container.decode(Bool.self, forKey: .isSuddenDeath)
    self.category = try container.decode(TopicCategory.self, forKey: .category)
    self.prompt = try container.decodeIfPresent(DebatePrompt.self, forKey: .prompt)
    self.yourBase = try container.decode(Ideology.self, forKey: .yourBase)
    self.opponentBase = try container.decode(Ideology.self, forKey: .opponentBase)
    self.yourMove = try container.decodeIfPresent(Ideology.self, forKey: .yourMove)
    self.opponentMove = try container.decodeIfPresent(Ideology.self, forKey: .opponentMove)
    self.yourAnchorAfter = try container.decode(Ideology.self, forKey: .yourAnchorAfter)
    self.opponentAnchorAfter = try container.decode(Ideology.self, forKey: .opponentAnchorAfter)
    self.yourDeltaHalfPoints = try container.decode(Int.self, forKey: .yourDeltaHalfPoints)
    self.opponentDeltaHalfPoints = try container.decode(Int.self, forKey: .opponentDeltaHalfPoints)
    self.yourTotalHalfPoints = try container.decode(Int.self, forKey: .yourTotalHalfPoints)
    self.opponentTotalHalfPoints = try container.decode(Int.self, forKey: .opponentTotalHalfPoints)
    self.winner = try container.decode(RelativeWinner.self, forKey: .winner)
    self.yourMoveWasAutoPick =
      try container.decodeIfPresent(Bool.self, forKey: .yourMoveWasAutoPick) ?? false
    self.opponentMoveWasAutoPick =
      try container.decodeIfPresent(Bool.self, forKey: .opponentMoveWasAutoPick) ?? false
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
      opponentTotalHalfPoints: isPlayerOne ? p2TotalHalfPoints : p1TotalHalfPoints,
      yourMoveWasAutoPick: isPlayerOne ? p1IsAutoPick : p2IsAutoPick,
      opponentMoveWasAutoPick: isPlayerOne ? p2IsAutoPick : p1IsAutoPick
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
  public let myConsecutiveAutoPicks: Int
  public let opponentConsecutiveAutoPicks: Int
  public let myFastForwardActive: Bool
  public let opponentFastForwardActive: Bool
  public let targetHalfPoints: Int?
  public let endReason: MatchEndReason?

  public var isFinished: Bool {
    if case .finished = phase {
      return true
    }
    return false
  }

  public init(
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
    myConsecutiveAutoPicks: Int = 0,
    opponentConsecutiveAutoPicks: Int = 0,
    myFastForwardActive: Bool = false,
    opponentFastForwardActive: Bool = false,
    targetHalfPoints: Int? = nil,
    endReason: MatchEndReason? = nil
  ) {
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
    self.myConsecutiveAutoPicks = myConsecutiveAutoPicks
    self.opponentConsecutiveAutoPicks = opponentConsecutiveAutoPicks
    self.myFastForwardActive = myFastForwardActive
    self.opponentFastForwardActive = opponentFastForwardActive
    self.targetHalfPoints = targetHalfPoints
    self.endReason = endReason
  }

  private enum CodingKeys: String, CodingKey {
    case myBase
    case opponentBase
    case myBases
    case opponentBases
    case myAnchor
    case opponentAnchor
    case myAvailableOptions
    case opponentAvailableOptions
    case currentCategory
    case schedule
    case myHalfPoints
    case opponentHalfPoints
    case phase
    case currentPrompt
    case myPendingMove
    case opponentHasSubmitted
    case history
    case myConsecutiveMisses
    case opponentConsecutiveMisses
    case myConsecutiveAutoPicks
    case opponentConsecutiveAutoPicks
    case myFastForwardActive
    case opponentFastForwardActive
    case targetHalfPoints
    case endReason
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self.myBase = try container.decode(Ideology.self, forKey: .myBase)
    self.opponentBase = try container.decode(Ideology.self, forKey: .opponentBase)
    self.myBases = try container.decode(CategoryBaseProfile.self, forKey: .myBases)
    self.opponentBases = try container.decode(CategoryBaseProfile.self, forKey: .opponentBases)
    self.myAnchor = try container.decode(Ideology.self, forKey: .myAnchor)
    self.opponentAnchor = try container.decode(Ideology.self, forKey: .opponentAnchor)
    self.myAvailableOptions = try container.decode([Ideology].self, forKey: .myAvailableOptions)
    self.opponentAvailableOptions = try container.decode(
      [Ideology].self, forKey: .opponentAvailableOptions)
    self.currentCategory = try container.decode(TopicCategory.self, forKey: .currentCategory)
    self.schedule = try container.decode(TopicSchedule.self, forKey: .schedule)
    self.myHalfPoints = try container.decode(Int.self, forKey: .myHalfPoints)
    self.opponentHalfPoints = try container.decode(Int.self, forKey: .opponentHalfPoints)
    self.phase = try container.decode(VisibleMatchPhase.self, forKey: .phase)
    self.currentPrompt = try container.decodeIfPresent(DebatePrompt.self, forKey: .currentPrompt)
    self.myPendingMove = try container.decodeIfPresent(Ideology.self, forKey: .myPendingMove)
    self.opponentHasSubmitted = try container.decode(Bool.self, forKey: .opponentHasSubmitted)
    self.history = try container.decode([VisibleTurnResolution].self, forKey: .history)
    self.myConsecutiveMisses =
      try container.decodeIfPresent(Int.self, forKey: .myConsecutiveMisses) ?? 0
    self.opponentConsecutiveMisses =
      try container.decodeIfPresent(Int.self, forKey: .opponentConsecutiveMisses) ?? 0
    self.myConsecutiveAutoPicks =
      try container.decodeIfPresent(Int.self, forKey: .myConsecutiveAutoPicks) ?? 0
    self.opponentConsecutiveAutoPicks =
      try container.decodeIfPresent(Int.self, forKey: .opponentConsecutiveAutoPicks) ?? 0
    self.myFastForwardActive =
      try container.decodeIfPresent(Bool.self, forKey: .myFastForwardActive) ?? false
    self.opponentFastForwardActive =
      try container.decodeIfPresent(Bool.self, forKey: .opponentFastForwardActive) ?? false
    self.targetHalfPoints = try container.decodeIfPresent(Int.self, forKey: .targetHalfPoints)
    self.endReason = try container.decodeIfPresent(MatchEndReason.self, forKey: .endReason)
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
  public internal(set) var p1ConsecutiveAutoPicks: Int
  public internal(set) var p2ConsecutiveAutoPicks: Int
  public internal(set) var p1ReturnedFromAbsence: Bool
  public internal(set) var p2ReturnedFromAbsence: Bool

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
    self.p1ConsecutiveAutoPicks = 0
    self.p2ConsecutiveAutoPicks = 0
    self.p1ReturnedFromAbsence = false
    self.p2ReturnedFromAbsence = false
  }

  private enum CodingKeys: String, CodingKey {
    case p1Bases
    case p2Bases
    case rules
    case schedule
    case p1Anchor
    case p2Anchor
    case p1HalfPoints
    case p2HalfPoints
    case phase
    case pendingP1Move
    case pendingP2Move
    case history
    case endReason
    case forfeitedBy
    case p1ConsecutiveMisses
    case p2ConsecutiveMisses
    case p1ConsecutiveAutoPicks
    case p2ConsecutiveAutoPicks
    case p1ReturnedFromAbsence
    case p2ReturnedFromAbsence
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self.p1Bases = try container.decode(CategoryBaseProfile.self, forKey: .p1Bases)
    self.p2Bases = try container.decode(CategoryBaseProfile.self, forKey: .p2Bases)
    self.rules = try container.decode(RuleSet.self, forKey: .rules)
    self.schedule = try container.decode(TopicSchedule.self, forKey: .schedule)
    self.p1Anchor = try container.decode(Ideology.self, forKey: .p1Anchor)
    self.p2Anchor = try container.decode(Ideology.self, forKey: .p2Anchor)
    self.p1HalfPoints = try container.decode(Int.self, forKey: .p1HalfPoints)
    self.p2HalfPoints = try container.decode(Int.self, forKey: .p2HalfPoints)
    self.phase = try container.decode(MatchPhase.self, forKey: .phase)
    self.pendingP1Move = try container.decodeIfPresent(Ideology.self, forKey: .pendingP1Move)
    self.pendingP2Move = try container.decodeIfPresent(Ideology.self, forKey: .pendingP2Move)
    self.history = try container.decode([TurnResolution].self, forKey: .history)
    self.endReason = try container.decodeIfPresent(MatchEndReason.self, forKey: .endReason)
    self.forfeitedBy = try container.decodeIfPresent(PlayerSeat.self, forKey: .forfeitedBy)
    self.p1ConsecutiveMisses =
      try container.decodeIfPresent(Int.self, forKey: .p1ConsecutiveMisses) ?? 0
    self.p2ConsecutiveMisses =
      try container.decodeIfPresent(Int.self, forKey: .p2ConsecutiveMisses) ?? 0
    self.p1ConsecutiveAutoPicks =
      try container.decodeIfPresent(Int.self, forKey: .p1ConsecutiveAutoPicks) ?? 0
    self.p2ConsecutiveAutoPicks =
      try container.decodeIfPresent(Int.self, forKey: .p2ConsecutiveAutoPicks) ?? 0
    self.p1ReturnedFromAbsence =
      try container.decodeIfPresent(Bool.self, forKey: .p1ReturnedFromAbsence) ?? false
    self.p2ReturnedFromAbsence =
      try container.decodeIfPresent(Bool.self, forKey: .p2ReturnedFromAbsence) ?? false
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

  public func consecutiveAutoPicks(for seat: PlayerSeat) -> Int {
    switch seat {
    case .playerOne: p1ConsecutiveAutoPicks
    case .playerTwo: p2ConsecutiveAutoPicks
    }
  }

  public func hasReturnedFromAbsence(for seat: PlayerSeat) -> Bool {
    switch seat {
    case .playerOne: p1ReturnedFromAbsence
    case .playerTwo: p2ReturnedFromAbsence
    }
  }

  /// Whether this seat is currently counted as absent under the v4 end-of-match rule.
  /// Remains `true` after `.playerReturned` until the player submits a real manual pick.
  public func isAbsentForEndRule(for seat: PlayerSeat) -> Bool {
    guard rules.autoPickOnTimeout, let threshold = rules.fastForwardAutoPickThreshold, threshold > 0
    else {
      return false
    }
    return consecutiveAutoPicks(for: seat) >= threshold
  }

  /// Whether the room should waive the full turn timer for this seat (fast-forward mode).
  /// Cleared temporarily by `.playerReturned` so a reconnecting player receives the full timer.
  public func isFastForwardAutoPick(for seat: PlayerSeat) -> Bool {
    isAbsentForEndRule(for: seat) && !hasReturnedFromAbsence(for: seat)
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
        myConsecutiveAutoPicks: p1ConsecutiveAutoPicks,
        opponentConsecutiveAutoPicks: p2ConsecutiveAutoPicks,
        myFastForwardActive: isFastForwardAutoPick(for: .playerOne),
        opponentFastForwardActive: isFastForwardAutoPick(for: .playerTwo),
        targetHalfPoints: rules.targetHalfPoints,
        endReason: endReason
      )
    case .playerTwo:
      PlayerVisibleMatchState(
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
        myConsecutiveAutoPicks: p2ConsecutiveAutoPicks,
        opponentConsecutiveAutoPicks: p1ConsecutiveAutoPicks,
        myFastForwardActive: isFastForwardAutoPick(for: .playerTwo),
        opponentFastForwardActive: isFastForwardAutoPick(for: .playerOne),
        targetHalfPoints: rules.targetHalfPoints,
        endReason: endReason
      )
    }
  }

  public static func start(
    p1Bases: CategoryBaseProfile,
    p2Bases: CategoryBaseProfile,
    rules: RuleSet = RuleSet(),
    using rng: inout some RandomNumberGenerator,
    promptPool: [DebatePrompt] = DebatePrompts.all,
    excludedPromptIds: Set<String> = []
  ) -> MatchState {
    let schedule = DebatePrompts.drawSchedule(
      categoriesCount: rules.categoriesPerMatch,
      questionsPerCategory: rules.questionsPerCategory,
      totalStandardTurns: rules.standardTurns,
      suddenDeathTurns: rules.maxSuddenDeathTurns,
      using: &rng,
      from: promptPool,
      excludedPromptIds: excludedPromptIds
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
    promptPool: [DebatePrompt] = DebatePrompts.all,
    excludedPromptIds: Set<String> = []
  ) -> MatchState {
    start(
      p1Bases: .uniform(p1Base),
      p2Bases: .uniform(p2Base),
      rules: rules,
      using: &rng,
      promptPool: promptPool,
      excludedPromptIds: excludedPromptIds
    )
  }
}
