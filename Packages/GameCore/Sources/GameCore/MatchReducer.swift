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
      case .playerReturned(_, let index): index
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

      if next.rules.enforceDialWindow && !next.rules.allowFlipFlop
        && !ideology.isAvailable(from: seatAnchor)
      {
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

      if next.pendingP1Move != nil, next.pendingP2Move != nil {
        return resolveCurrentTurn(
          state: next,
          turnIndex: turnIndex,
          isSuddenDeath: isSuddenDeath,
          p1AutoPick: false,
          p2AutoPick: false
        )
      }

      return (next, nil)

    case .playerReturned(let seat, _):
      switch seat {
      case .playerOne:
        next.p1ReturnedFromAbsence = true
      case .playerTwo:
        next.p2ReturnedFromAbsence = true
      }
      return (next, nil)

    case .forfeit(let seat, _):
      next.pendingP1Move = nil
      next.pendingP2Move = nil
      next.phase = .finished(.winner(seat.opponent))
      next.endReason = .forfeitQuit
      next.forfeitedBy = seat
      return (next, nil)

    case .turnTimedOut:
      let p1Auto = next.rules.autoPickOnTimeout && next.pendingP1Move == nil
      let p2Auto = next.rules.autoPickOnTimeout && next.pendingP2Move == nil
      return resolveCurrentTurn(
        state: next,
        turnIndex: turnIndex,
        isSuddenDeath: isSuddenDeath,
        p1AutoPick: p1Auto,
        p2AutoPick: p2Auto
      )
    }
  }

  private static func resolveCurrentTurn(
    state: MatchState,
    turnIndex: Int,
    isSuddenDeath: Bool,
    p1AutoPick: Bool,
    p2AutoPick: Bool
  ) -> (state: MatchState, resolution: TurnResolution?) {
    var next = state
    let p1Move: Ideology? = p1AutoPick ? next.p1Anchor : next.pendingP1Move
    let p2Move: Ideology? = p2AutoPick ? next.p2Anchor : next.pendingP2Move
    let category = next.currentCategory
    let p1Base = next.currentP1Base
    let p2Base = next.currentP2Base
    let p1PartyBase = next.currentP1PartyBase
    let p2PartyBase = next.currentP2PartyBase
    let score = Scoring.scoreTurn(
      p1Move: p1Move,
      p2Move: p2Move,
      p1Base: p1Base,
      p2Base: p2Base,
      p1PartyBase: p1PartyBase,
      p2PartyBase: p2PartyBase,
      p1Anchor: next.p1Anchor,
      p2Anchor: next.p2Anchor,
      rules: next.rules
    )

    let p1Delta: Int
    let p2Delta: Int
    if next.rules.usePollTugOfWar {
      let pollCap = max(2, next.rules.startingPollHalfPoints * 2)
      let rawSwing = score.p1HalfPoints - score.p2HalfPoints
      let prevP1 = next.p1HalfPoints
      let prevP2 = next.p2HalfPoints
      let clampedP1 = min(pollCap, max(0, prevP1 + rawSwing))
      let clampedP2 = pollCap - clampedP1
      next.p1HalfPoints = clampedP1
      next.p2HalfPoints = clampedP2
      p1Delta = clampedP1 - prevP1
      p2Delta = clampedP2 - prevP2
    } else {
      next.p1HalfPoints += score.p1HalfPoints
      next.p2HalfPoints += score.p2HalfPoints
      p1Delta = score.p1HalfPoints
      p2Delta = score.p2HalfPoints
    }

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
      p1PartyBase: p1PartyBase,
      p2PartyBase: p2PartyBase,
      p1Move: p1Move,
      p2Move: p2Move,
      p1AnchorAfter: p1AnchorAfter,
      p2AnchorAfter: p2AnchorAfter,
      p1DeltaHalfPoints: p1Delta,
      p2DeltaHalfPoints: p2Delta,
      p1TotalHalfPoints: next.p1HalfPoints,
      p2TotalHalfPoints: next.p2HalfPoints,
      p1IsAutoPick: p1AutoPick,
      p2IsAutoPick: p2AutoPick,
      p1WasFlipFlop: score.p1WasFlipFlop,
      p2WasFlipFlop: score.p2WasFlipFlop,
      resolutionKind: score.kind
    )

    next.history.append(resolution)
    next.pendingP1Move = nil
    next.pendingP2Move = nil

    if next.rules.autoPickOnTimeout {
      next.p1ConsecutiveAutoPicks = p1AutoPick ? next.p1ConsecutiveAutoPicks + 1 : 0
      next.p2ConsecutiveAutoPicks = p2AutoPick ? next.p2ConsecutiveAutoPicks + 1 : 0
      next.p1ConsecutiveMisses = next.p1ConsecutiveAutoPicks
      next.p2ConsecutiveMisses = next.p2ConsecutiveAutoPicks
    } else {
      next.p1ConsecutiveMisses = p1Move == nil ? next.p1ConsecutiveMisses + 1 : 0
      next.p2ConsecutiveMisses = p2Move == nil ? next.p2ConsecutiveMisses + 1 : 0
      next.p1ConsecutiveAutoPicks = 0
      next.p2ConsecutiveAutoPicks = 0
    }

    next.p1ReturnedFromAbsence = false
    next.p2ReturnedFromAbsence = false

    // Legacy v3 missed-turn forfeit outranks the score, even on the final turn.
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

    // v4: if both players are simultaneously absent, end immediately as double forfeit.
    if next.rules.autoPickOnTimeout
      && next.isAbsentForEndRule(for: .playerOne)
      && next.isAbsentForEndRule(for: .playerTwo)
    {
      next.phase = .finished(.draw)
      next.endReason = .doubleForfeit
      next.forfeitedBy = nil
      return (next, resolution)
    }

    let nextTurnIndex = turnIndex + 1

    let reachedTarget: Bool
    if next.rules.usePollTugOfWar {
      let pollCap = max(2, next.rules.startingPollHalfPoints * 2)
      let landslide = next.p1HalfPoints >= pollCap || next.p2HalfPoints >= pollCap
      let remainingStandardTurns =
        isSuddenDeath ? 0 : max(0, next.rules.standardTurns - nextTurnIndex)
      let maxComeback = remainingStandardTurns * next.rules.maxSingleTurnSwingHalfPoints
      let pollLead = abs(next.p1HalfPoints - next.rules.startingPollHalfPoints)
      let mathematicalKnockout =
        !isSuddenDeath && remainingStandardTurns > 0 && pollLead > maxComeback
      reachedTarget = landslide || mathematicalKnockout
    } else if let target = next.rules.targetHalfPoints, target > 0 {
      reachedTarget =
        (next.p1HalfPoints >= target || next.p2HalfPoints >= target)
        && next.p1HalfPoints != next.p2HalfPoints
    } else {
      reachedTarget = false
    }

    var reachedTerminalFinish = false

    if reachedTarget {
      reachedTerminalFinish = true
    } else if !isSuddenDeath {
      if nextTurnIndex < next.rules.standardTurns {
        next.phase = .awaitingMoves(turnIndex: nextTurnIndex, isSuddenDeath: false)
      } else if next.p1HalfPoints != next.p2HalfPoints {
        reachedTerminalFinish = true
      } else if next.rules.maxSuddenDeathTurns > 0 {
        next.phase = .awaitingMoves(turnIndex: nextTurnIndex, isSuddenDeath: true)
      } else {
        reachedTerminalFinish = true
      }
    } else {
      if next.p1HalfPoints != next.p2HalfPoints {
        reachedTerminalFinish = true
      } else if nextTurnIndex < next.rules.maxTotalTurns {
        next.phase = .awaitingMoves(turnIndex: nextTurnIndex, isSuddenDeath: true)
      } else {
        reachedTerminalFinish = true
      }
    }

    if reachedTerminalFinish {
      if next.rules.autoPickOnTimeout {
        let p1Absent = next.isAbsentForEndRule(for: .playerOne)
        let p2Absent = next.isAbsentForEndRule(for: .playerTwo)
        if p1Absent && p2Absent {
          next.phase = .finished(.draw)
          next.endReason = .doubleForfeit
          next.forfeitedBy = nil
        } else if p1Absent {
          next.phase = .finished(.winner(.playerTwo))
          next.endReason = .forfeitMissedTurns
          next.forfeitedBy = .playerOne
        } else if p2Absent {
          next.phase = .finished(.winner(.playerOne))
          next.endReason = .forfeitMissedTurns
          next.forfeitedBy = .playerTwo
        } else if next.p1HalfPoints != next.p2HalfPoints {
          let winner: PlayerSeat = next.p1HalfPoints > next.p2HalfPoints ? .playerOne : .playerTwo
          next.phase = .finished(.winner(winner))
          next.endReason = .completed
          next.forfeitedBy = nil
        } else {
          next.phase = .finished(.draw)
          next.endReason = .completed
          next.forfeitedBy = nil
        }
      } else {
        if next.p1HalfPoints != next.p2HalfPoints {
          let winner: PlayerSeat = next.p1HalfPoints > next.p2HalfPoints ? .playerOne : .playerTwo
          next.phase = .finished(.winner(winner))
        } else {
          next.phase = .finished(.draw)
        }
        next.endReason = .completed
        next.forfeitedBy = nil
      }
    }

    return (next, resolution)
  }

  /// Returns `true` when one seat has submitted a move and the waiting rival is in v4 fast-forward
  /// absence mode (has NOT fired `.playerReturned`), so the room should resolve immediately via
  /// `.turnTimedOut(turnIndex:)` instead of stalling the active player for the full timer.
  public static func shouldFastForwardResolve(state: MatchState) -> Bool {
    guard state.rules.autoPickOnTimeout, case .awaitingMoves = state.phase else {
      return false
    }
    if state.pendingP1Move != nil, state.pendingP2Move == nil {
      return state.isFastForwardAutoPick(for: .playerTwo)
    }
    if state.pendingP2Move != nil, state.pendingP1Move == nil {
      return state.isFastForwardAutoPick(for: .playerOne)
    }
    return false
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
