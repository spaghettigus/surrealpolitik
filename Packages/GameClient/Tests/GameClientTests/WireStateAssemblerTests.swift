import Foundation
import GameCore
import GameWire
import Testing

@testable import GameClient

@Suite("WireStateAssembler Round-Trip Proof")
struct WireStateAssemblerTests {
  @Test(
    "Round-trip multi-turn, sudden-death, missed-turn, quit-forfeit, and completed states for both seats"
  )
  func roundTripAllMatchScenariosForBothSeats() throws {
    let scenarios: [(String, MatchState)] = [
      ("mid-match multi-turn", try makeMultiTurnMidMatchState()),
      ("sudden death", try makeSuddenDeathState()),
      ("missed turn", try makeMissedTurnState()),
      ("quit forfeit", try makeQuitForfeitState()),
      ("completed match", try makeCompletedMatchState()),
    ]

    let p1Look = CandidateLook.boarMagnate
    let p2Look = CandidateLook.vultureSenator
    let receivedAt = ContinuousClock.now

    for (_, state) in scenarios {
      for seat in PlayerSeat.allCases {
        let setup = WireProjector.setup(
          state: state,
          seat: seat,
          yourLook: seat == .playerOne ? p1Look : p2Look,
          opponentLook: seat == .playerOne ? p2Look : p1Look,
          yourUsername: seat == .playerOne ? "Ada" : "Babbage",
          opponentUsername: seat == .playerOne ? "Babbage" : "Ada"
        )
        let progress = WireProjector.progress(state: state, seat: seat)
        let history = state.history.map { WireProjector.turnResult($0, for: seat) }

        var assembler = WireStateAssembler()
        let board = assembler.assemble(
          setup: setup,
          progress: progress,
          history: history,
          receivedAt: receivedAt
        )

        let expected = state.visibleState(for: seat)
        let assembled = board.visibleState

        // Exact equality of all fields over the 3 scheduled categories.
        let scheduled = WireProjector.scheduledCategories(in: state.schedule)
        #expect(scheduled.count <= 3)
        for category in scheduled {
          #expect(assembled.myBases.base(for: category) == expected.myBases.base(for: category))
          #expect(
            assembled.opponentBases.base(for: category)
              == expected.opponentBases.base(for: category)
          )
        }

        // Normalize expected bases to the 3 scheduled categories and assert exact struct equality.
        let expectedPruned = PlayerVisibleMatchState(
          myBase: expected.myBase,
          opponentBase: expected.opponentBase,
          myBases: CategoryBaseProfile(
            bases: WireProjector.prunedBases(expected.myBases, for: state.schedule)
          ),
          opponentBases: CategoryBaseProfile(
            bases: WireProjector.prunedBases(expected.opponentBases, for: state.schedule)
          ),
          myAnchor: expected.myAnchor,
          opponentAnchor: expected.opponentAnchor,
          myAvailableOptions: expected.myAvailableOptions,
          opponentAvailableOptions: expected.opponentAvailableOptions,
          currentCategory: expected.currentCategory,
          schedule: expected.schedule,
          myHalfPoints: expected.myHalfPoints,
          opponentHalfPoints: expected.opponentHalfPoints,
          phase: expected.phase,
          currentPrompt: expected.currentPrompt,
          myPendingMove: expected.myPendingMove,
          opponentHasSubmitted: expected.opponentHasSubmitted,
          history: expected.history,
          myConsecutiveMisses: expected.myConsecutiveMisses,
          opponentConsecutiveMisses: expected.opponentConsecutiveMisses,
          endReason: expected.endReason
        )
        #expect(assembled == expectedPruned)
        #expect(board.rules == state.rules)
        #expect(board.opponentHasLocked == expected.opponentHasSubmitted)
      }
    }
  }

  @Test("Incremental turnResolved and matchFinished updates stay identical to full projection")
  func incrementalUpdatesMatchProjection() throws {
    var rng = DeterministicRNG(seed: 99)
    var state = MatchState.start(
      p1Bases: sampleBasesA(),
      p2Bases: sampleBasesB(),
      rules: .standardOnline,
      using: &rng
    )
    let now = ContinuousClock.now

    let initialSetup = WireProjector.setup(
      state: state,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator
    )
    var assembler = WireStateAssembler()
    _ = assembler.assemble(
      setup: initialSetup,
      progress: WireProjector.progress(state: state, seat: .playerOne),
      history: [],
      receivedAt: now
    )

    // Play 3 turns incrementally to cross into category 2 (turn 3 is a category boundary).
    for _ in 0..<3 {
      let turnIndex = try #require(state.currentTurnIndex)
      let p1Opt = try #require(state.availableOptions(for: .playerOne).first)
      let p2Opt = try #require(state.availableOptions(for: .playerTwo).last)
      let (s1, _) = try MatchReducer.reduce(
        state: state,
        event: .submitMove(seat: .playerOne, turnIndex: turnIndex, ideology: p1Opt)
      )
      let (s2, res) = try MatchReducer.reduce(
        state: s1,
        event: .submitMove(seat: .playerTwo, turnIndex: turnIndex, ideology: p2Opt)
      )
      state = s2
      let resolution = try #require(res)

      let wireResolved = TurnResolved(
        result: WireProjector.turnResult(resolution, for: .playerOne),
        progress: WireProjector.progress(
          state: state,
          seat: .playerOne,
          timer: WireTurnTimer(
            turnIndex: resolution.turnIndex + 1,
            opensInMs: 1_000,
            remainingMs: 15_000,
            limitMs: 15_000
          )
        )
      )
      let appliedOpt = assembler.apply(turnResolved: wireResolved, receivedAt: now)
      let applied = try #require(appliedOpt)
      #expect(applied.0 == resolution.visible(for: .playerOne))
      #expect(applied.1.visibleState.history.count == state.history.count)
      #expect(applied.1.visibleState.myHalfPoints == state.p1HalfPoints)
      #expect(applied.1.deadline?.turnIndex == resolution.turnIndex + 1)
    }

    // Apply forfeit finish at the category boundary (turn 3) and compare FULL PlayerVisibleMatchState.
    let forfeitTurn = try #require(state.currentTurnIndex)
    let (finishedState, _) = try MatchReducer.reduce(
      state: state,
      event: .forfeit(seat: .playerTwo, turnIndex: forfeitTurn)
    )
    let wireFinished = try #require(
      WireProjector.matchFinished(state: finishedState, seat: .playerOne)
    )
    let finishedBoardOpt = assembler.apply(matchFinished: wireFinished)
    let finishedBoard = try #require(finishedBoardOpt)
    let expected = finishedState.visibleState(for: .playerOne)
    let expectedPruned = PlayerVisibleMatchState(
      myBase: expected.myBase,
      opponentBase: expected.opponentBase,
      myBases: CategoryBaseProfile(
        bases: WireProjector.prunedBases(expected.myBases, for: finishedState.schedule)
      ),
      opponentBases: CategoryBaseProfile(
        bases: WireProjector.prunedBases(expected.opponentBases, for: finishedState.schedule)
      ),
      myAnchor: expected.myAnchor,
      opponentAnchor: expected.opponentAnchor,
      myAvailableOptions: expected.myAvailableOptions,
      opponentAvailableOptions: expected.opponentAvailableOptions,
      currentCategory: expected.currentCategory,
      schedule: expected.schedule,
      myHalfPoints: expected.myHalfPoints,
      opponentHalfPoints: expected.opponentHalfPoints,
      phase: expected.phase,
      currentPrompt: expected.currentPrompt,
      myPendingMove: expected.myPendingMove,
      opponentHasSubmitted: expected.opponentHasSubmitted,
      history: expected.history,
      myConsecutiveMisses: expected.myConsecutiveMisses,
      opponentConsecutiveMisses: expected.opponentConsecutiveMisses,
      endReason: expected.endReason
    )
    #expect(finishedBoard.visibleState == expectedPruned)
    #expect(finishedBoard.deadline == nil)
  }

  @Test("Unknown wire end reason and outcome are never silently misclassified")
  func unknownEndReasonAndOutcomeNotMisclassified() throws {
    var rng = DeterministicRNG(seed: 101)
    let state = MatchState.start(
      p1Bases: sampleBasesA(),
      p2Bases: sampleBasesB(),
      rules: .standardOnline,
      using: &rng
    )
    let setup = WireProjector.setup(
      state: state,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator
    )
    var assembler = WireStateAssembler()
    _ = assembler.assemble(
      setup: setup,
      progress: WireProjector.progress(state: state, seat: .playerOne),
      history: [],
      receivedAt: ContinuousClock.now
    )

    // Unknown outcome must NOT fabricate .draw on the board.
    let unknownOutcomeFinished = MatchFinished(
      outcome: .unknown("futureOutcome"),
      reason: .unknown("futureReason"),
      forfeitedBy: nil,
      yourTotalHalfPoints: 4,
      opponentTotalHalfPoints: 4
    )
    #expect(assembler.apply(matchFinished: unknownOutcomeFinished) == nil)

    // Known outcome + unknown reason must leave endReason == nil (never fabricate .completed).
    let unknownReasonFinished = MatchFinished(
      outcome: .youWon,
      reason: .unknown("futureReason"),
      forfeitedBy: nil,
      yourTotalHalfPoints: 6,
      opponentTotalHalfPoints: 2
    )
    let boardOpt = assembler.apply(matchFinished: unknownReasonFinished)
    let board = try #require(boardOpt)
    #expect(board.visibleState.phase == .finished(.youWon))
    #expect(board.visibleState.endReason == nil)
    #expect(ClientMatchEndReason(wire: .unknown("futureReason")) == .unknown("futureReason"))
  }

  @Test(
    "WireStateAssembler maps stage host, omits badge on nil/unknown host, and picks host podium")
  func stageAssemblyAndHostPodiumSelection() throws {
    let state = try makeMultiTurnMidMatchState()
    let now = ContinuousClock().now
    let progress = WireProjector.progress(state: state, seat: .playerOne)

    // Omitted stage (older server) -> host == nil
    let setupNoStage = WireProjector.setup(
      state: state, seat: .playerOne, yourLook: .boarMagnate, opponentLook: .vultureSenator)
    var assembler = WireStateAssembler()
    let boardNoStage = assembler.assemble(
      setup: setupNoStage, progress: progress, history: [], receivedAt: now)
    #expect(boardNoStage.stage.host == nil)
    #expect(boardNoStage.stage.hostStageLook.podiumId == StageCatalog.broadsheetLecternId)

    // Active viewer stage carries 5-slot theme/chrome/pinwheel + yourPodium while preserving opponent's podium
    let customStage = WireMatchStage(
      host: .you,
      activeThemeId: StageCatalog.midnightGrandOperaId,
      activeLightingId: StageCatalog.gildedFootlightsId,
      activeChromeId: StageCatalog.velvetPlaybillChromeId,
      activePinwheelId: StageCatalog.gildedOperaPinwheelId,
      yourPodiumId: StageCatalog.broadsheetLecternId,
      opponentPodiumId: StageCatalog.grandOperaPodiumId
    )
    let setupCustom = WireProjector.setup(
      state: state,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator,
      stage: customStage
    )
    let boardCustom = assembler.assemble(
      setup: setupCustom, progress: progress, history: [], receivedAt: now)
    #expect(boardCustom.stage.host == .you)
    #expect(boardCustom.stage.activeStageLook.themeId == StageCatalog.midnightGrandOperaId)
    #expect(boardCustom.stage.activeStageLook.chromeId == StageCatalog.velvetPlaybillChromeId)
    #expect(boardCustom.stage.activeStageLook.pinwheelId == StageCatalog.gildedOperaPinwheelId)
    #expect(boardCustom.stage.activeStageLook.podiumId == StageCatalog.broadsheetLecternId)
    #expect(boardCustom.stage.opponentPodiumId == StageCatalog.grandOperaPodiumId)

    // Unknown wire host -> client host == nil (neutral badge hidden)
    let unknownHostStage = WireMatchStage(
      host: .unknown("neutralEvent"),
      activeThemeId: StageCatalog.midnightGrandOperaId,
      activeLightingId: StageCatalog.parlorDaylightId,
      yourPodiumId: StageCatalog.grandOperaPodiumId,
      opponentPodiumId: StageCatalog.broadsheetLecternId
    )
    let setupUnknownHost = WireProjector.setup(
      state: state,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator,
      stage: unknownHostStage
    )
    let boardUnknownHost = assembler.assemble(
      setup: setupUnknownHost, progress: progress, history: [], receivedAt: now)
    #expect(boardUnknownHost.stage.host == nil)
    #expect(boardUnknownHost.stage.activeThemeId == StageCatalog.midnightGrandOperaId)
  }

  // MARK: - Scenario Builders

  private func sampleBasesA() -> CategoryBaseProfile {
    CategoryBaseProfile(bases: [
      .monetarySurrealism: .radical,
      .impossibleTransit: .liberal,
      .publicSpectacle: .moderate,
      .parlorBureaucracy: .conservative,
      .celestialCustoms: .reactionary,
    ])
  }

  private func sampleBasesB() -> CategoryBaseProfile {
    CategoryBaseProfile(bases: [
      .monetarySurrealism: .conservative,
      .impossibleTransit: .reactionary,
      .publicSpectacle: .radical,
      .parlorBureaucracy: .liberal,
      .celestialCustoms: .moderate,
    ])
  }

  private func makeMultiTurnMidMatchState() throws -> MatchState {
    var rng = DeterministicRNG(seed: 1)
    var state = MatchState.start(
      p1Bases: sampleBasesA(),
      p2Bases: sampleBasesB(),
      rules: .standardOnline,
      using: &rng
    )
    for _ in 0..<4 {
      let turnIndex = try #require(state.currentTurnIndex)
      let m1 = try #require(state.availableOptions(for: .playerOne).first)
      let m2 = try #require(state.availableOptions(for: .playerTwo).last)
      (state, _) = try MatchReducer.reduce(
        state: state,
        event: .submitMove(seat: .playerOne, turnIndex: turnIndex, ideology: m1)
      )
      (state, _) = try MatchReducer.reduce(
        state: state,
        event: .submitMove(seat: .playerTwo, turnIndex: turnIndex, ideology: m2)
      )
    }
    // Leave playerOne with a pending move on turn 4.
    let turnIndex = try #require(state.currentTurnIndex)
    let pending = try #require(state.availableOptions(for: .playerOne).first)
    (state, _) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerOne, turnIndex: turnIndex, ideology: pending)
    )
    return state
  }

  private func makeSuddenDeathState() throws -> MatchState {
    var rng = DeterministicRNG(seed: 2)
    var state = MatchState.start(
      p1Bases: .uniform(.moderate),
      p2Bases: .uniform(.moderate),
      rules: .standardOnline,
      using: &rng
    )
    // Play identical moves every turn to tie through all 9 standard turns into sudden death.
    for _ in 0..<state.rules.standardTurns {
      let turnIndex = try #require(state.currentTurnIndex)
      let pick = try #require(state.availableOptions(for: .playerOne).first)
      (state, _) = try MatchReducer.reduce(
        state: state,
        event: .submitMove(seat: .playerOne, turnIndex: turnIndex, ideology: pick)
      )
      (state, _) = try MatchReducer.reduce(
        state: state,
        event: .submitMove(seat: .playerTwo, turnIndex: turnIndex, ideology: pick)
      )
    }
    guard case .awaitingMoves(_, let isSD) = state.phase, isSD else {
      throw AssemblerTestError.expectedSuddenDeath
    }
    return state
  }

  private func makeMissedTurnState() throws -> MatchState {
    var rng = DeterministicRNG(seed: 3)
    var state = MatchState.start(
      p1Bases: sampleBasesA(),
      p2Bases: sampleBasesB(),
      rules: .standardOnline,
      using: &rng
    )
    let turnIndex = try #require(state.currentTurnIndex)
    let m1 = try #require(state.availableOptions(for: .playerOne).first)
    (state, _) = try MatchReducer.reduce(
      state: state,
      event: .submitMove(seat: .playerOne, turnIndex: turnIndex, ideology: m1)
    )
    (state, _) = try MatchReducer.reduce(
      state: state,
      event: .turnTimedOut(turnIndex: turnIndex)
    )
    return state
  }

  private func makeQuitForfeitState() throws -> MatchState {
    var rng = DeterministicRNG(seed: 4)
    var state = MatchState.start(
      p1Bases: sampleBasesA(),
      p2Bases: sampleBasesB(),
      rules: .standardOnline,
      using: &rng
    )
    let turnIndex = try #require(state.currentTurnIndex)
    (state, _) = try MatchReducer.reduce(
      state: state,
      event: .forfeit(seat: .playerOne, turnIndex: turnIndex)
    )
    return state
  }

  private func makeCompletedMatchState() throws -> MatchState {
    var rng = DeterministicRNG(seed: 5)
    var state = MatchState.start(
      p1Bases: sampleBasesA(),
      p2Bases: sampleBasesB(),
      rules: .standardOnline,
      using: &rng
    )
    while !state.isFinished {
      let turnIndex = try #require(state.currentTurnIndex)
      let m1 = try #require(state.availableOptions(for: .playerOne).first)
      let m2 = try #require(state.availableOptions(for: .playerTwo).last)
      (state, _) = try MatchReducer.reduce(
        state: state,
        event: .submitMove(seat: .playerOne, turnIndex: turnIndex, ideology: m1)
      )
      (state, _) = try MatchReducer.reduce(
        state: state,
        event: .submitMove(seat: .playerTwo, turnIndex: turnIndex, ideology: m2)
      )
    }
    return state
  }

  @Test(
    "v5 non-uniform party fields assemble and persist across snapshot, presence, moves, turns, and matchFinished"
  )
  func v5PartyFieldsAssembleAndPersist() throws {
    var rng = DeterministicRNG(seed: 1927)
    let p1Bases = CategoryBaseProfile(bases: [
      .monetarySurrealism: .conservative,
      .impossibleTransit: .conservative,
      .publicSpectacle: .radical,
      .parlorBureaucracy: .radical,
      .celestialCustoms: .liberal,
      .landAndIndustry: .conservative,
      .healthAndWelfare: .moderate,
    ])
    let p2Bases = CategoryBaseProfile(bases: [
      .monetarySurrealism: .radical,
      .impossibleTransit: .liberal,
      .publicSpectacle: .conservative,
      .parlorBureaucracy: .conservative,
      .celestialCustoms: .reactionary,
      .landAndIndustry: .moderate,
      .healthAndWelfare: .liberal,
    ])
    let p1Party = PoliticalPartyCatalog.cryptoKeepers
    let p2Party = PoliticalPartyCatalog.prairiePansies
    let p1Platform = p1Party.platformProfile(for: p1Bases)
    let p2Platform = p2Party.platformProfile(for: p2Bases)

    var state = MatchState.start(
      p1Bases: p1Bases,
      p2Bases: p2Bases,
      rules: .v5Online,
      using: &rng,
      p1PartyId: p1Party.id,
      p2PartyId: p2Party.id,
      p1PartyBases: p1Platform,
      p2PartyBases: p2Platform
    )
    let setup = WireProjector.setup(
      state: state,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator
    )
    let now = ContinuousClock.now
    var assembler = WireStateAssembler()
    let initial = assembler.assemble(
      setup: setup,
      progress: WireProjector.progress(state: state, seat: .playerOne),
      history: [],
      receivedAt: now
    )
    #expect(initial.visibleState.myPartyId == p1Party.id)
    #expect(initial.visibleState.opponentPartyId == p2Party.id)
    #expect(initial.visibleState.myPartyBase == state.currentP1PartyBase)
    #expect(initial.visibleState.opponentPartyBase == state.currentP2PartyBase)
    #expect(initial.visibleState.myPartyBases?.bases.count == 5)
    #expect(initial.visibleState.opponentPartyBases?.bases.count == 5)
    // Verify non-uniformity so category indexing is genuinely exercised.
    #expect(Set(initial.visibleState.myPartyBases?.bases.values.map(\.self) ?? []).count > 1)

    let afterPresenceOpt = assembler.applyOpponentPresence(isConnected: false)
    let afterPresence = try #require(afterPresenceOpt)
    #expect(afterPresence.visibleState.myPartyId == p1Party.id)
    #expect(afterPresence.visibleState.opponentPartyId == p2Party.id)
    #expect(afterPresence.visibleState.myPartyBase == state.currentP1PartyBase)
    #expect(afterPresence.visibleState.opponentPartyBase == state.currentP2PartyBase)
    #expect(afterPresence.visibleState.myPartyBases == initial.visibleState.myPartyBases)
    #expect(
      afterPresence.visibleState.opponentPartyBases == initial.visibleState.opponentPartyBases)

    let afterAckOpt = assembler.applyMoveAccepted(ideology: .liberal)
    let afterAck = try #require(afterAckOpt)
    #expect(afterAck.visibleState.myPartyId == p1Party.id)
    #expect(afterAck.visibleState.opponentPartyId == p2Party.id)
    #expect(afterAck.visibleState.myPartyBase == state.currentP1PartyBase)
    #expect(afterAck.visibleState.opponentPartyBase == state.currentP2PartyBase)

    let afterOppLockedOpt = assembler.applyOpponentLocked()
    let afterOppLocked = try #require(afterOppLockedOpt)
    #expect(afterOppLocked.visibleState.myPartyId == p1Party.id)
    #expect(afterOppLocked.visibleState.opponentPartyId == p2Party.id)
    #expect(afterOppLocked.visibleState.myPartyBases == initial.visibleState.myPartyBases)
    #expect(
      afterOppLocked.visibleState.opponentPartyBases == initial.visibleState.opponentPartyBases
    )

    // Advance across block boundary (turns 0..3) so finishedCategory differs from turn 0's category.
    var wireHistory: [WireTurnResult] = []
    for turn in 0..<4 {
      let m1 = try #require(state.availableOptions(for: .playerOne).first)
      let m2 = try #require(state.availableOptions(for: .playerTwo).last)
      (state, _) = try MatchReducer.reduce(
        state: state,
        event: .submitMove(seat: .playerOne, turnIndex: turn, ideology: m1)
      )
      let resolved: TurnResolution?
      (state, resolved) = try MatchReducer.reduce(
        state: state,
        event: .submitMove(seat: .playerTwo, turnIndex: turn, ideology: m2)
      )
      let turnResult = WireProjector.turnResult(try #require(resolved), for: .playerOne)
      wireHistory.append(turnResult)
      let afterTurnOpt = assembler.apply(
        turnResolved: TurnResolved(
          result: turnResult,
          progress: WireProjector.progress(state: state, seat: .playerOne)
        ),
        receivedAt: now
      )
      let (visibleTurn, afterTurn) = try #require(afterTurnOpt)
      #expect(visibleTurn.yourPartyBase == resolved?.p1PartyBase)
      #expect(visibleTurn.opponentPartyBase == resolved?.p2PartyBase)
      #expect(afterTurn.visibleState.myPartyId == p1Party.id)
      #expect(afterTurn.visibleState.opponentPartyId == p2Party.id)
      #expect(afterTurn.visibleState.myPartyBase == state.currentP1PartyBase)
      #expect(afterTurn.visibleState.opponentPartyBase == state.currentP2PartyBase)
    }

    // Re-assemble from an active mid-match snapshot (turn 4)
    let activeSnapshotBoard = assembler.assemble(
      setup: setup,
      progress: WireProjector.progress(state: state, seat: .playerOne),
      history: wireHistory,
      receivedAt: now
    )
    #expect(activeSnapshotBoard.visibleState.myPartyId == p1Party.id)
    #expect(activeSnapshotBoard.visibleState.opponentPartyId == p2Party.id)
    #expect(activeSnapshotBoard.visibleState.myPartyBase == state.currentP1PartyBase)
    #expect(activeSnapshotBoard.visibleState.opponentPartyBase == state.currentP2PartyBase)

    let finishedCategory = try #require(wireHistory.last?.category)
    let afterFinishedOpt = assembler.apply(
      matchFinished: MatchFinished(
        outcome: .youWon,
        reason: .completed,
        forfeitedBy: nil,
        yourTotalHalfPoints: 30,
        opponentTotalHalfPoints: 12
      )
    )
    let afterFinished = try #require(afterFinishedOpt)
    #expect(afterFinished.visibleState.myPartyId == p1Party.id)
    #expect(afterFinished.visibleState.opponentPartyId == p2Party.id)
    #expect(afterFinished.visibleState.myPartyBase == p1Platform.base(for: finishedCategory))
    #expect(afterFinished.visibleState.opponentPartyBase == p2Platform.base(for: finishedCategory))
    #expect(afterFinished.visibleState.myPartyBases == initial.visibleState.myPartyBases)
    #expect(
      afterFinished.visibleState.opponentPartyBases == initial.visibleState.opponentPartyBases
    )

    // Re-assemble from a finished snapshot
    let (finishedState, _) = try MatchReducer.reduce(
      state: state,
      event: .forfeit(seat: .playerTwo, turnIndex: 4)
    )
    let finishedProgress = WireProjector.progress(state: finishedState, seat: .playerOne)
    let finishedSnapshotBoard = assembler.assemble(
      setup: setup,
      progress: finishedProgress,
      history: wireHistory,
      receivedAt: now
    )
    #expect(finishedSnapshotBoard.visibleState.myPartyId == p1Party.id)
    #expect(finishedSnapshotBoard.visibleState.opponentPartyId == p2Party.id)
    #expect(
      finishedSnapshotBoard.visibleState.myPartyBase == p1Platform.base(for: finishedCategory))
    #expect(
      finishedSnapshotBoard.visibleState.opponentPartyBase == p2Platform.base(for: finishedCategory)
    )
  }

  @Test(
    "WireStateAssembler preserves RuleSet v6 50/50 poll totals, Flip-Flop, and Conviction Clash")
  func v6PollAndFlipFlopAssembly() throws {
    let prompts = DebatePrompts.prompts(for: .monetarySurrealism)
    let schedule = TopicSchedule(
      blocks: [TopicBlock(category: .monetarySurrealism, prompts: Array(prompts.prefix(3)))],
      suddenDeathCategory: .monetarySurrealism,
      suddenDeathPrompts: [prompts[3]]
    )
    var state = MatchState(
      p1Bases: .uniform(.liberal),
      p2Bases: .uniform(.conservative),
      rules: .v6Online,
      schedule: schedule,
      p1PartyId: PoliticalPartyCatalog.witchesAndStitchesID,
      p2PartyId: PoliticalPartyCatalog.bleachedBrassID,
      p1PartyBases: .uniform(.liberal),
      p2PartyBases: .uniform(.conservative)
    )
    let setup = WireProjector.setup(
      state: state,
      seat: .playerOne,
      yourLook: .boarMagnate,
      opponentLook: .vultureSenator
    )
    let now = ContinuousClock.now
    var assembler = WireStateAssembler()
    let initial = assembler.assemble(
      setup: setup,
      progress: WireProjector.progress(state: state, seat: .playerOne),
      history: [],
      receivedAt: now
    )
    #expect(initial.rules == RuleSet.v6Online)
    #expect(initial.visibleState.myHalfPoints == 100)
    #expect(initial.visibleState.opponentHalfPoints == 100)

    // Turn 0: P1 plays Liberal, P2 Flip-Flops to Radical -> Extreme beats Mainstream.
    (state, _) = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .liberal))
    let resolved0: TurnResolution?
    (state, resolved0) = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerTwo, turnIndex: 0, ideology: .radical))
    let turn0Wire = WireProjector.turnResult(try #require(resolved0), for: .playerOne)
    let applied0 = assembler.apply(
      turnResolved: TurnResolved(
        result: turn0Wire,
        progress: WireProjector.progress(state: state, seat: .playerOne)),
      receivedAt: now
    )
    let (visible0, board0) = try #require(applied0)
    #expect(visible0.opponentMoveWasFlipFlop == true)
    #expect(visible0.yourMoveWasFlipFlop == false)
    #expect(board0.visibleState.myHalfPoints + board0.visibleState.opponentHalfPoints == 200)
    #expect(board0.visibleState.myHalfPoints < 100)
    #expect(board0.visibleState.opponentHalfPoints > 100)

    // Turn 1: P1 (anchor Liberal, Lib+Lib=+2) plays Liberal vs P2 (anchor Radical, Con+Con=+2)
    // Flip-Flops to Conservative (+2 - 1 = +1) -> Conviction Clash won by P1!
    (state, _) = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerOne, turnIndex: 1, ideology: .liberal))
    let resolved1: TurnResolution?
    (state, resolved1) = try MatchReducer.reduce(
      state: state, event: .submitMove(seat: .playerTwo, turnIndex: 1, ideology: .conservative))
    let turn1Wire = WireProjector.turnResult(try #require(resolved1), for: .playerOne)
    let applied1 = assembler.apply(
      turnResolved: TurnResolved(
        result: turn1Wire,
        progress: WireProjector.progress(state: state, seat: .playerOne)),
      receivedAt: now
    )
    let (visible1, board1) = try #require(applied1)
    #expect(visible1.resolutionKind == .convictionClash)
    #expect(visible1.opponentMoveWasFlipFlop == true)
    #expect(board1.visibleState.myHalfPoints + board1.visibleState.opponentHalfPoints == 200)

    // Reconnect snapshot assembly preserves Flip-Flop, Conviction Clash, and exact poll totals.
    var reconnected = WireStateAssembler()
    let snapshotBoard = reconnected.assemble(
      setup: setup,
      progress: WireProjector.progress(state: state, seat: .playerOne),
      history: [turn0Wire, turn1Wire],
      receivedAt: now
    )
    #expect(snapshotBoard.visibleState.history.count == 2)
    #expect(snapshotBoard.visibleState.history[0].opponentMoveWasFlipFlop == true)
    #expect(snapshotBoard.visibleState.history[1].resolutionKind == .convictionClash)
    #expect(snapshotBoard.visibleState.myHalfPoints == board1.visibleState.myHalfPoints)
    #expect(snapshotBoard.visibleState.opponentHalfPoints == board1.visibleState.opponentHalfPoints)
  }
}

private enum AssemblerTestError: Error {
  case expectedSuddenDeath
}

private struct DeterministicRNG: RandomNumberGenerator {
  private var state: UInt64

  init(seed: UInt64) {
    self.state = seed
  }

  mutating func next() -> UInt64 {
    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return state
  }
}
