public enum MatchReducer {
  public static func reduce(
    state: MatchState,
    event: MatchEvent
  ) throws(MatchError) -> (state: MatchState, resolution: TurnResolution?) {
    guard case .awaitingMoves(let turnIndex, let isSuddenDeath) = state.phase else {
      throw .matchFinished
    }

    let eventTurnIndex =
      switch event {
      case .submitMove(_, let index, _): index
      case .turnTimedOut(let index): index
      case .forfeit(_, let index): index
      }
    guard eventTurnIndex == turnIndex else {
      throw .staleTurn(expected: turnIndex, actual: eventTurnIndex)
    }

    var next = state
    switch event {
    case .submitMove(let seat, _, let ideology):
      let seatAnchor: Ideology
      switch seat {
      case .playerOne:
        guard next.pendingP1Move == nil else {
          throw .alreadySubmitted(.playerOne)
        }
        seatAnchor = next.p1Anchor
      case .playerTwo:
        guard next.pendingP2Move == nil else {
          throw .alreadySubmitted(.playerTwo)
        }
        seatAnchor = next.p2Anchor
      }

      if next.rules.enforceDialWindow && !ideology.isAvailable(from: seatAnchor) {
        throw .ideologyOutOfRange(
          ideology: ideology,
          anchor: seatAnchor,
          allowed: seatAnchor.availableDialOptions
        )
      }

      switch seat {
      case .playerOne:
        next.pendingP1Move = ideology
      case .playerTwo:
        next.pendingP2Move = ideology
      }

      guard next.pendingP1Move != nil, next.pendingP2Move != nil else {
        return (next, nil)
      }
      return resolveCurrentTurn(
        state: next,
        turnIndex: turnIndex,
        isSuddenDeath: isSuddenDeath
      )

    case .forfeit(let seat, _):
      next.pendingP1Move = nil
      next.pendingP2Move = nil
      next.phase = .finished(.winner(seat.opponent))
      next.endReason = .forfeitQuit
      next.forfeitedBy = seat
      return (next, nil)

    case .turnTimedOut:
      return resolveCurrentTurn(
        state: next,
        turnIndex: turnIndex,
        isSuddenDeath: isSuddenDeath
      )
    }
  }

  private static func resolveCurrentTurn(
    state: MatchState,
    turnIndex: Int,
    isSuddenDeath: Bool
  ) -> (state: MatchState, resolution: TurnResolution?) {
    var next = state
    let p1Move = next.pendingP1Move
    let p2Move = next.pendingP2Move
    let category = next.currentCategory
    let p1Base = next.currentP1Base
    let p2Base = next.currentP2Base
    let score = Scoring.scoreTurn(
      p1Move: p1Move,
      p2Move: p2Move,
      p1Base: p1Base,
      p2Base: p2Base,
      rules: next.rules
    )

    next.p1HalfPoints += score.p1HalfPoints
    next.p2HalfPoints += score.p2HalfPoints

    let p1AnchorAfter = p1Move ?? next.p1Anchor
    let p2AnchorAfter = p2Move ?? next.p2Anchor
    next.p1Anchor = p1AnchorAfter
    next.p2Anchor = p2AnchorAfter

    let resolution = TurnResolution(
      turnIndex: turnIndex,
      isSuddenDeath: isSuddenDeath,
      category: category,
      prompt: next.currentPrompt,
      p1Base: p1Base,
      p2Base: p2Base,
      p1Move: p1Move,
      p2Move: p2Move,
      p1AnchorAfter: p1AnchorAfter,
      p2AnchorAfter: p2AnchorAfter,
      p1DeltaHalfPoints: score.p1HalfPoints,
      p2DeltaHalfPoints: score.p2HalfPoints,
      p1TotalHalfPoints: next.p1HalfPoints,
      p2TotalHalfPoints: next.p2HalfPoints
    )

    next.history.append(resolution)
    next.pendingP1Move = nil
    next.pendingP2Move = nil

    next.p1ConsecutiveMisses = p1Move == nil ? next.p1ConsecutiveMisses + 1 : 0
    next.p2ConsecutiveMisses = p2Move == nil ? next.p2ConsecutiveMisses + 1 : 0

    // A forfeit for missed turns outranks the score, even on the final turn.
    if let limit = next.rules.forfeitAfterConsecutiveMisses, limit > 0 {
      let p1Forfeited = next.p1ConsecutiveMisses >= limit
      let p2Forfeited = next.p2ConsecutiveMisses >= limit
      if p1Forfeited && p2Forfeited {
        next.phase = .finished(.draw)
        next.endReason = .doubleForfeit
        next.forfeitedBy = nil
        return (next, resolution)
      } else if p1Forfeited {
        next.phase = .finished(.winner(.playerTwo))
        next.endReason = .forfeitMissedTurns
        next.forfeitedBy = .playerOne
        return (next, resolution)
      } else if p2Forfeited {
        next.phase = .finished(.winner(.playerOne))
        next.endReason = .forfeitMissedTurns
        next.forfeitedBy = .playerTwo
        return (next, resolution)
      }
    }

    let nextTurnIndex = turnIndex + 1
    if !isSuddenDeath {
      if nextTurnIndex < next.rules.standardTurns {
        next.phase = .awaitingMoves(turnIndex: nextTurnIndex, isSuddenDeath: false)
      } else if next.p1HalfPoints != next.p2HalfPoints {
        let winner: PlayerSeat = next.p1HalfPoints > next.p2HalfPoints ? .playerOne : .playerTwo
        next.phase = .finished(.winner(winner))
      } else if next.rules.maxSuddenDeathTurns > 0 {
        next.phase = .awaitingMoves(turnIndex: nextTurnIndex, isSuddenDeath: true)
      } else {
        next.phase = .finished(.draw)
      }
    } else {
      if next.p1HalfPoints != next.p2HalfPoints {
        let winner: PlayerSeat = next.p1HalfPoints > next.p2HalfPoints ? .playerOne : .playerTwo
        next.phase = .finished(.winner(winner))
      } else if nextTurnIndex < next.rules.maxTotalTurns {
        next.phase = .awaitingMoves(turnIndex: nextTurnIndex, isSuddenDeath: true)
      } else {
        next.phase = .finished(.draw)
      }
    }

    if next.isFinished {
      next.endReason = .completed
      next.forfeitedBy = nil
    }

    return (next, resolution)
  }
}

public enum TurnTimer {
  public static func remainingTime<C: Clock>(
    startedAt: C.Instant,
    clock: C,
    rules: RuleSet
  ) -> Duration? where C.Duration == Duration {
    guard let limit = rules.turnTimeLimit else {
      return nil
    }
    let elapsed = startedAt.duration(to: clock.now)
    let remaining = limit - elapsed
    return remaining > .zero ? remaining : .zero
  }

  public static func isExpired<C: Clock>(
    startedAt: C.Instant,
    clock: C,
    rules: RuleSet
  ) -> Bool where C.Duration == Duration {
    guard let remaining = remainingTime(startedAt: startedAt, clock: clock, rules: rules) else {
      return false
    }
    return remaining <= .zero
  }
}
