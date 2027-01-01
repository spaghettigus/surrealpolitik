import GameClient
import GameCore
import SwiftUI
import Testing
import UIKit

@testable import GameUI

@Suite("New-Player Guidance, Two-Beat Reveal Choreography & Broadsheet Polish")
@MainActor
struct OnboardingAndRevealChoreographyTests {

  // MARK: - Deterministic Per-Token Sleep Gate (Zero Real Wall-Clock Sleeping!)

  private actor SleepGate {
    private var continuations: [Int: CheckedContinuation<Void, Never>] = [:]
    private var recordedDurations: [Duration] = []
    private var nextToken = 0
    private var totalStarted = 0

    func sleep(_ duration: Duration) async {
      let token = nextToken
      nextToken += 1
      totalStarted += 1
      recordedDurations.append(duration)
      await withTaskCancellationHandler {
        await withCheckedContinuation { continuation in
          continuations[token] = continuation
        }
      } onCancel: {
        Task { await self.release(token: token) }
      }
    }

    func totalCalls() -> Int {
      totalStarted
    }

    func durations() -> [Duration] {
      recordedDurations
    }

    func isPending(token: Int) -> Bool {
      continuations[token] != nil
    }

    func release(token: Int) {
      guard let continuation = continuations.removeValue(forKey: token) else { return }
      continuation.resume()
    }

    func releaseAll() {
      let pending = continuations
      continuations.removeAll()
      for (_, continuation) in pending {
        continuation.resume()
      }
    }
  }

  private func waitForSleepCall(_ gate: SleepGate, expectedTotal: Int) async throws {
    for _ in 0..<200 {
      if await gate.totalCalls() >= expectedTotal { return }
      await Task.yield()
    }
    let actual = await gate.totalCalls()
    try #require(
      actual >= expectedTotal,
      "Expected at least \(expectedTotal) revealSleep calls, got \(actual)"
    )
  }

  private func makeResolution(
    turnIndex: Int = 0,
    yourMove: Ideology? = .radical,
    opponentMove: Ideology? = .liberal,
    yourBase: Ideology = .radical,
    opponentBase: Ideology = .conservative,
    yourPartyBase: Ideology? = .radical,
    opponentPartyBase: Ideology? = .conservative,
    yourDeltaHalfPoints: Int = 14,
    opponentDeltaHalfPoints: Int = -14,
    yourTotalHalfPoints: Int = 114,
    opponentTotalHalfPoints: Int = 86,
    yourMoveWasFlipFlop: Bool = false,
    opponentMoveWasFlipFlop: Bool = false,
    resolutionKind: TurnResolutionKind = .standardWin
  ) -> (VisibleTurnResolution, MatchBoard) {
    var rng = SeededRandomNumberGenerator(seed: 1926)
    let schedule = DebatePrompts.drawSchedule(rules: .v6Offline, using: &rng)
    let state = MatchState(
      p1Bases: .uniform(yourBase),
      p2Bases: .uniform(opponentBase),
      rules: .v6Offline,
      schedule: schedule,
      p1StartingAnchor: yourMove ?? .moderate,
      p2StartingAnchor: opponentMove ?? .moderate,
      p1PartyId: PoliticalPartyCatalog.witchesAndStitchesID,
      p2PartyId: PoliticalPartyCatalog.taurineThicknecksID,
      p1PartyBases: yourPartyBase.map { .uniform($0) },
      p2PartyBases: opponentPartyBase.map { .uniform($0) }
    )
    let prompt = schedule.prompt(forTurn: 0) ?? DebatePrompts.all[0]
    let resolution = VisibleTurnResolution(
      turnIndex: turnIndex,
      isSuddenDeath: false,
      category: prompt.category,
      prompt: prompt,
      yourBase: yourBase,
      opponentBase: opponentBase,
      yourPartyBase: yourPartyBase,
      opponentPartyBase: opponentPartyBase,
      yourMove: yourMove,
      opponentMove: opponentMove,
      yourAnchorAfter: yourMove ?? .moderate,
      opponentAnchorAfter: opponentMove ?? .moderate,
      yourDeltaHalfPoints: yourDeltaHalfPoints,
      opponentDeltaHalfPoints: opponentDeltaHalfPoints,
      yourTotalHalfPoints: yourTotalHalfPoints,
      opponentTotalHalfPoints: opponentTotalHalfPoints,
      yourMoveWasFlipFlop: yourMoveWasFlipFlop,
      opponentMoveWasFlipFlop: opponentMoveWasFlipFlop,
      resolutionKind: resolutionKind
    )
    let board = MatchBoard(
      visibleState: state.visibleState(for: .playerOne),
      rules: .v6Offline,
      opponentLook: .vultureSenator,
      opponentName: "Vulture Senator"
    )
    return (resolution, board)
  }

  // MARK: - Phase 1: Fresh-Install Onboarding & Turn 1 Micro-Coach Persistence

  @Test("Fresh install surfaces Quiz callout and Turn 1 coach, then retires both permanently")
  func freshInstallGuidanceLifecycleAndPersistence() {
    let store = InMemoryCandidateProfileStore()
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: store,
      soundPlayer: SilentSoundPlayer(),
      focusGuardDuration: .zero,
      revealOpeningBeatDuration: .zero
    )

    // Fresh store: neither quiz nor first turn completed yet
    #expect(model.hasCompletedQuiz == false)
    #expect(model.hasCompletedFirstTurn == false)

    // Start match before first ballot -> Turn 1 coach shows in placeholder while activeWheelCue stays nil
    model.startMatch()
    #expect(model.activeWheelCue == nil)
    let coach = model.firstTurnCoachPlaceholder
    #expect(coach != nil)
    #expect(coach?.contains("Tap any slice") == true)

    // Focusing a slice before Turn 1 prefixes "Tap again to cast · " and keeps opens/holds guidance
    let pick = model.availableOptions[0]
    model.tapPinwheelSlice(pick)
    #expect(model.firstTurnCoachPlaceholder == nil)
    #expect(model.activeWheelCue?.hasPrefix("Tap again to cast · ") == true)

    // Casting the first ballot permanently retires Turn 1 coach and persists to store
    let pulseBefore = model.castConfirmPulseCount
    model.castFocusedIdeology()
    #expect(model.hasCompletedFirstTurn == true)
    #expect(model.castConfirmPulseCount == pulseBefore + 1)
    #expect(store.loadHasCompletedFirstTurn(accountKey: ProfileAccountKey.guest) == true)

    model.advanceAfterReveal()
    #expect(model.firstTurnCoachPlaceholder == nil)
    model.tapPinwheelSlice(model.availableOptions[0])
    #expect(model.activeWheelCue?.hasPrefix("Tap again to cast · ") == false)

    // Completing the quiz retires the first-launch Quiz callout and persists base profile
    model.openAlignmentQuiz()
    for _ in 0..<model.quizQuestions.count {
      model.selectQuizAnswer(.liberal)
      model.advanceQuiz()
    }
    #expect(model.screen == .quizResult)
    model.confirmPartySelectionAndFinishQuiz()
    #expect(model.hasCompletedQuiz == true)

    // Relaunching against the same store keeps both onboarding milestones retired
    let relaunched = MatchFlowModel(
      seed: 1926,
      profileStore: store,
      soundPlayer: SilentSoundPlayer(),
      focusGuardDuration: .zero,
      revealOpeningBeatDuration: .zero
    )
    #expect(relaunched.hasCompletedQuiz == true)
    #expect(relaunched.hasCompletedFirstTurn == true)

    // Clearing the store resets both cleanly
    store.clear(accountKey: ProfileAccountKey.guest)
    #expect(store.loadHasCompletedFirstTurn(accountKey: ProfileAccountKey.guest) == false)
    let afterClear = MatchFlowModel(
      seed: 1926,
      profileStore: store,
      soundPlayer: SilentSoundPlayer(),
      focusGuardDuration: .zero,
      revealOpeningBeatDuration: .zero
    )
    #expect(afterClear.hasCompletedQuiz == false)
    #expect(afterClear.hasCompletedFirstTurn == false)
  }

  // MARK: - Phase 2: Two-Beat Turn Reveal Choreography, Guards, Badges & Cancellation

  @Test("Decisive turn plays Beat 1 defeated speaker with non-scoring tags, then Beat 2 verdict")
  func twoBeatDecisiveRevealChoreography() async throws {
    let gate = SleepGate()
    let audio = SilentSoundPlayer()
    let driver = ChoreographyStubDriver()
    var now = ContinuousClock.now
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: audio,
      focusGuardDuration: .zero,
      revealOpeningBeatDuration: .milliseconds(1_050),
      revealVerdictGuardDuration: .milliseconds(350),
      revealSleep: { await gate.sleep($0) },
      nowProvider: { now },
      driver: driver
    )
    let (resolution, board) = makeResolution(
      yourMove: .radical,
      opponentMove: .liberal,
      yourBase: .radical,
      opponentBase: .liberal,
      yourPartyBase: .radical,
      opponentPartyBase: .liberal,
      yourDeltaHalfPoints: 14,
      opponentDeltaHalfPoints: -14,
      yourTotalHalfPoints: 114,
      opponentTotalHalfPoints: 86,
      resolutionKind: .standardWin
    )

    driver.emit(.started(board))
    driver.emit(.resolved(resolution, board))
    try await waitForSleepCall(gate, expectedTotal: 1)

    // Beat 1: defeated opponent speaks first, score holds 50/50, and badges carry ZERO fake "+1%" claims
    #expect(model.isRevealingTurn == true)
    #expect(model.revealBeat == .openingSpeaker)
    #expect(model.revealOpeningSpeaker == .opponent)
    #expect(model.opponentPose == .speaking)
    #expect(model.playerPose == .smug)
    #expect(model.opponentShoutCount == 1)
    #expect(model.playerWinCount == 0)
    #expect(model.opponentLoseCount == 0)
    #expect(model.displayYourHalfPoints == 100)
    #expect(model.displayOpponentHalfPoints == 100)
    #expect(audio.playedScaleSequences.isEmpty)
    #expect(model.revealHighlight == .standard)
    #expect(model.revealBeatFooterTitle == "Rival Takes the Mic")

    let beat1Card = try #require(model.activeRevealSpeechCard)
    #expect(beat1Card.speaker == .opponent)
    #expect(beat1Card.isCounterRebuttal == false)
    #expect(beat1Card.ideologyName == "LIBERAL")
    #expect(beat1Card.modifierBadges == ["PERSONAL BASE", "PARTY LINE"])
    #expect(beat1Card.modifierBadges.allSatisfy { !$0.contains("%") })

    // Releasing sleeper #0 auto-advances cleanly into Beat 2 (verdict)
    await gate.release(token: 0)
    for _ in 0..<40 where model.revealBeat != .verdict {
      await Task.yield()
    }

    #expect(model.revealBeat == .verdict)
    #expect(model.playerPose == .victorious)
    #expect(model.opponentPose == .defeated)
    #expect(model.playerWinCount == 1)
    #expect(model.opponentLoseCount == 1)
    #expect(model.displayYourHalfPoints == 114)
    #expect(model.displayOpponentHalfPoints == 86)
    #expect(audio.playedScaleSequences.count == 1)
    #expect(
      audio.playedScaleSequences.last?.map(\.degree)
        == BellPitchMapping.correctResultPhrase.map(\.degree)
    )

    let beat2Card = try #require(model.activeRevealSpeechCard)
    #expect(beat2Card.speaker == .you)
    #expect(beat2Card.isCounterRebuttal == true)
    #expect(beat2Card.verdictRuleBadge == "EXTREME > MAINSTREAM")
    #expect(beat2Card.deltaBadge == "+7%")
    #expect(beat2Card.modifierBadges.contains("BASE +1%"))
    #expect(beat2Card.modifierBadges.contains("PARTY +1%"))

    // Accidental tap intended for REBUT right as Beat 2 arrives (within 350ms) MUST NOT dismiss verdict
    now += .milliseconds(100)
    model.advanceAfterReveal()
    #expect(model.isRevealingTurn == true)

    // Once the 350ms guard passes, advanceAfterReveal() dismisses cleanly
    now += .milliseconds(260)
    model.advanceAfterReveal()
    #expect(model.isRevealingTurn == false)
  }

  @Test("skipToVerdictBeat interrupts Beat 1 immediately without double-firing Beat 2")
  func skipToVerdictBeatIsIdempotentAndCancelsPendingTask() async throws {
    let gate = SleepGate()
    let audio = SilentSoundPlayer()
    let driver = ChoreographyStubDriver()
    var now = ContinuousClock.now
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: audio,
      focusGuardDuration: .zero,
      revealOpeningBeatDuration: .milliseconds(1_050),
      revealVerdictGuardDuration: .milliseconds(350),
      revealSleep: { await gate.sleep($0) },
      nowProvider: { now },
      driver: driver
    )
    let (resolution, board) = makeResolution()

    driver.emit(.started(board))
    driver.emit(.resolved(resolution, board))
    try await waitForSleepCall(gate, expectedTotal: 1)
    #expect(model.revealBeat == .openingSpeaker)

    // Manual skip jumps immediately to Beat 2 and arms the accidental double-tap guard
    model.skipToVerdictBeat()
    #expect(model.revealBeat == .verdict)
    #expect(model.playerWinCount == 1)
    #expect(audio.playedScaleSequences.count == 1)

    // Rapid second tap on the same footer slot within 350ms is guarded
    now += .milliseconds(150)
    model.advanceAfterReveal()
    #expect(model.isRevealingTurn == true)

    // Releasing the cancelled sleep task and calling skip again must NOT double-fire
    await gate.release(token: 0)
    for _ in 0..<20 { await Task.yield() }
    model.skipToVerdictBeat()
    #expect(model.playerWinCount == 1)
    #expect(audio.playedScaleSequences.count == 1)

    now += .milliseconds(250)
    model.advanceAfterReveal()
    #expect(model.isRevealingTurn == false)
  }

  @Test("Deadlock opening speaker splits deterministically by (turnIndex + seed) % 2")
  func deadlockSpeakerOrderIsDeterministic() {
    let modelEvenSeed = MatchFlowModel(
      seed: 200,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      focusGuardDuration: .zero,
      revealOpeningBeatDuration: .zero
    )
    let (tieTurn0, _) = makeResolution(
      turnIndex: 0,
      yourMove: .moderate,
      opponentMove: .moderate,
      yourDeltaHalfPoints: 0,
      opponentDeltaHalfPoints: 0,
      yourTotalHalfPoints: 100,
      opponentTotalHalfPoints: 100,
      resolutionKind: .deadlock
    )
    let (tieTurn1, _) = makeResolution(
      turnIndex: 1,
      yourMove: .moderate,
      opponentMove: .moderate,
      yourDeltaHalfPoints: 0,
      opponentDeltaHalfPoints: 0,
      yourTotalHalfPoints: 100,
      opponentTotalHalfPoints: 100,
      resolutionKind: .deadlock
    )
    #expect(modelEvenSeed.deterministicOpeningSpeaker(for: tieTurn0) == .you)
    #expect(modelEvenSeed.deterministicOpeningSpeaker(for: tieTurn1) == .opponent)
  }

  @Test("Reduce Motion collapses Beat 1 to 0ms both on arrival and mid-beat toggle")
  func reduceMotionCollapsesOpeningBeat() async throws {
    let gate = SleepGate()
    let audio = SilentSoundPlayer()
    let driver = ChoreographyStubDriver()
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: audio,
      focusGuardDuration: .zero,
      revealOpeningBeatDuration: .milliseconds(1_050),
      revealSleep: { await gate.sleep($0) },
      driver: driver
    )
    let (resolution, board) = makeResolution()

    // Enabling Reduce Motion before reveal jumps directly to Beat 2 with zero sleep calls and zero guard delay
    model.setReduceMotion(true)
    driver.emit(.started(board))
    driver.emit(.resolved(resolution, board))
    #expect(model.revealBeat == .verdict)
    #expect(model.playerWinCount == 1)
    #expect(await gate.totalCalls() == 0)
    model.advanceAfterReveal()
    #expect(model.isRevealingTurn == false)

    // Disabling Reduce Motion then toggling it on mid-Beat-1 promotes immediately
    model.setReduceMotion(false)
    driver.emit(.resolved(resolution, board))
    try await waitForSleepCall(gate, expectedTotal: 1)
    #expect(model.revealBeat == .openingSpeaker)
    model.setReduceMotion(true)
    #expect(model.revealBeat == .verdict)
    #expect(model.playerWinCount == 2)
  }

  @Test(
    "All four v9.2/v9.3 triggers, non-contradictory Mirror tags, and band-once Sweep fire cleanly")
  func v9SignatureReactionTriggersAndHighlights() {
    let driver = ChoreographyStubDriver()
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      focusGuardDuration: .zero,
      revealOpeningBeatDuration: .zero,
      driver: driver
    )

    // 1. Flip-Flop + Conviction Clash
    let (clashTurn, board1) = makeResolution(
      yourMove: .radical,
      opponentMove: .reactionary,
      yourDeltaHalfPoints: 12,
      opponentDeltaHalfPoints: -12,
      yourTotalHalfPoints: 112,
      opponentTotalHalfPoints: 88,
      yourMoveWasFlipFlop: true,
      opponentMoveWasFlipFlop: false,
      resolutionKind: .convictionClash
    )
    driver.emit(.started(board1))
    driver.emit(.resolved(clashTurn, board1))
    #expect(model.playerFlipFlopCount == 1)
    #expect(model.opponentFlipFlopCount == 0)
    #expect(model.playerClashCount == 1)
    #expect(model.opponentClashCount == 1)
    #expect(model.revealExtraStingerTitle == "CONVICTION CLASH DECIDED")
    // band-once: EXTRA! stinger already shows Conviction Clash visually; VoiceOver keeps it on the clipping
    #expect(model.activeRevealSpeechCard?.verdictRuleBadge == nil)
    #expect(model.activeRevealSpeechCard?.accessibilityRuleSummary == "Conviction Clash")
    #expect(model.activeRevealSpeechCard?.modifierBadges.contains("FLIP-FLOP -1%") == true)

    // 2. Authentic Mirror (+1%): descriptive tags ONLY + band-once (ribbon owns visual headline, VoiceOver keeps it)
    let (mirrorTurn, board2) = makeResolution(
      turnIndex: 1,
      yourMove: .liberal,
      opponentMove: .liberal,
      yourBase: .liberal,
      opponentBase: .conservative,
      yourPartyBase: .liberal,
      opponentPartyBase: .conservative,
      yourDeltaHalfPoints: 2,
      opponentDeltaHalfPoints: -2,
      yourTotalHalfPoints: 114,
      opponentTotalHalfPoints: 86,
      resolutionKind: .authenticMirror
    )
    driver.emit(.resolved(mirrorTurn, board2))
    #expect(model.playerAuthenticMirrorCount == 1)
    #expect(model.opponentAuthenticMirrorCount == 0)
    #expect(model.revealHighlight == .authenticMirror)
    #expect(model.activeRevealSpeechCard?.verdictRuleBadge == nil)
    #expect(model.activeRevealSpeechCard?.accessibilityRuleSummary == "Authentic Mirror +1%")
    #expect(model.activeRevealSpeechCard?.deltaBadge == "+1%")
    #expect(model.activeRevealSpeechCard?.modifierBadges == ["PERSONAL BASE", "PARTY LINE"])

    // 3. 100% Poll Sweep: RevealSurrealOverlay owns "EXTRA! 100% SWEEP" solely (band-once -> nil stinger!)
    let (sweepTurn, board3) = makeResolution(
      turnIndex: 8,
      yourMove: .radical,
      opponentMove: .liberal,
      yourDeltaHalfPoints: 14,
      opponentDeltaHalfPoints: -14,
      yourTotalHalfPoints: 200,
      opponentTotalHalfPoints: 0,
      resolutionKind: .standardWin
    )
    driver.emit(.resolved(sweepTurn, board3))
    #expect(model.playerPollSweepCount == 1)
    #expect(model.revealHighlight == .pollSweep)
    #expect(model.revealExtraStingerTitle == nil)
    #expect(model.playerScoreText == "100%")
    #expect(model.opponentScoreText == "0%")

    // 4. Mathematical Knockout (non-sweep) surfaces the single EXTRA! stinger cleanly
    let (koTurn, board4) = makeResolution(
      turnIndex: 12,
      yourMove: .radical,
      opponentMove: .liberal,
      yourDeltaHalfPoints: 14,
      opponentDeltaHalfPoints: -14,
      yourTotalHalfPoints: 160,
      opponentTotalHalfPoints: 40,
      resolutionKind: .standardWin
    )
    driver.emit(.resolved(koTurn, board4))
    #expect(model.revealHighlight == .standard)
    #expect(model.revealExtraStingerTitle == "EXTRA! MATHEMATICAL KNOCKOUT")
  }

  @Test("Stale Beat 1 timer from an earlier turn cannot prematurely end a later turn's Beat 1")
  func staleBeat1TimerCannotCutNextTurnShort() async throws {
    let gate = SleepGate()
    let audio = SilentSoundPlayer()
    let driver = ChoreographyStubDriver()
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: audio,
      focusGuardDuration: .zero,
      revealOpeningBeatDuration: .milliseconds(1_050),
      revealVerdictGuardDuration: .zero,
      revealSleep: { await gate.sleep($0) },
      driver: driver
    )
    let (turn0, board0) = makeResolution(turnIndex: 0)
    let (turn1, board1) = makeResolution(turnIndex: 1)

    // Turn 0 enters Beat 1 -> sleeper token 0 pending
    driver.emit(.started(board0))
    driver.emit(.resolved(turn0, board0))
    try await waitForSleepCall(gate, expectedTotal: 1)
    #expect(model.revealBeat == .openingSpeaker)

    // Advance straight past Turn 0 while sleeper 0 was pending, then resolve Turn 1 -> sleeper token 1 pending
    model.advanceAfterReveal()
    driver.emit(.resolved(turn1, board1))
    try await waitForSleepCall(gate, expectedTotal: 2)
    #expect(model.revealBeat == .openingSpeaker)
    #expect(model.lastResolution?.turnIndex == 1)
    #expect(model.playerWinCount == 0)

    // Releasing ONLY stale sleeper 0 must NOT advance Turn 1 out of Beat 1
    await gate.release(token: 0)
    for _ in 0..<20 { await Task.yield() }
    #expect(model.revealBeat == .openingSpeaker)
    #expect(model.playerWinCount == 0)
    #expect(audio.playedScaleSequences.isEmpty)

    // Now releasing sleeper 1 advances Turn 1 cleanly into Beat 2
    await gate.release(token: 1)
    for _ in 0..<40 where model.revealBeat != .verdict {
      await Task.yield()
    }
    #expect(model.revealBeat == .verdict)
    #expect(model.playerWinCount == 1)
    #expect(audio.playedScaleSequences.count == 1)
  }

  @Test("Sync, leave, returnToHome, and finished mid-Beat-1 obey cancellation & presentation rules")
  func beat1CancellationHygieneAcrossAllExits() async throws {
    let gate = SleepGate()
    let audio = SilentSoundPlayer()
    let driver = ChoreographyStubDriver()
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: audio,
      focusGuardDuration: .zero,
      revealOpeningBeatDuration: .milliseconds(1_050),
      revealVerdictGuardDuration: .zero,
      revealSleep: { await gate.sleep($0) },
      driver: driver
    )
    let (resolution, board) = makeResolution()

    // Case A: `.synced` mid-Beat-1 cancels pending Beat 2
    driver.emit(.started(board))
    driver.emit(.resolved(resolution, board))
    try await waitForSleepCall(gate, expectedTotal: 1)
    driver.emit(.synced(board))
    await gate.release(token: 0)
    for _ in 0..<15 { await Task.yield() }
    #expect(model.isRevealingTurn == false)
    #expect(model.playerWinCount == 0)
    #expect(audio.playedScaleSequences.isEmpty)

    // Case B: `leavePracticeMatch()` mid-Beat-1 cancels pending Beat 2
    driver.emit(.resolved(resolution, board))
    try await waitForSleepCall(gate, expectedTotal: 2)
    model.leavePracticeMatch()
    await gate.release(token: 1)
    for _ in 0..<15 { await Task.yield() }
    #expect(model.screen == .home)
    #expect(model.playerWinCount == 0)
    #expect(audio.playedScaleSequences.isEmpty)

    // Case C: `returnToHome()` mid-Beat-1 cancels pending Beat 2
    driver.emit(.started(board))
    driver.emit(.resolved(resolution, board))
    try await waitForSleepCall(gate, expectedTotal: 3)
    model.returnToHome()
    await gate.release(token: 2)
    for _ in 0..<15 { await Task.yield() }
    #expect(model.screen == .home)
    #expect(model.playerWinCount == 0)
    #expect(audio.playedScaleSequences.isEmpty)

    // Case D: `.finished` arriving mid-Beat-1 keeps reveal on screen until Beat 2 + advanceAfterReveal()
    driver.emit(.started(board))
    driver.emit(.resolved(resolution, board))
    try await waitForSleepCall(gate, expectedTotal: 4)
    driver.emit(
      .finished(
        MatchEnding(
          outcome: .youWon,
          endReason: .completed,
          yourTotalHalfPoints: 114,
          opponentTotalHalfPoints: 86
        )
      )
    )
    #expect(model.screen == .debate)
    #expect(model.revealBeat == .openingSpeaker)
    model.skipToVerdictBeat()
    #expect(model.revealBeat == .verdict)
    #expect(model.advanceButtonTitle == "Results")
    model.advanceAfterReveal()
    #expect(model.screen == .result)
    #expect(model.playerWinCount == 1)
  }

  // MARK: - Phase 3: Programmatic WCAG AAA Contrast Across All 3 Chromes & All 8 Parties

  @Test(
    "GazetteClippingCard, Extra Stinger, Horseshoe Help, and all 8 party pigments stay WCAG AAA")
  func newBroadsheetSurfacesMeetStrictAAAContrast() {
    let chromes: [StageLook] = [
      StageLook(
        themeId: StageCatalog.standardBroadsheetId, chromeId: StageCatalog.fineCottonChromeId),
      StageLook(
        themeId: StageCatalog.parlorEmeraldId, chromeId: StageCatalog.parchmentGildedChromeId),
      StageLook(
        themeId: StageCatalog.midnightGrandOperaId, chromeId: StageCatalog.velvetPlaybillChromeId),
    ]

    for look in chromes {
      let theme = SurrealpolitikTheme.resolve(for: look)
      let extraContrast = contrastRatio(theme.palette.inkOnDark, theme.palette.hudEspresso)
      #expect(
        extraContrast >= 7.0,
        "BroadsheetExtraStingerBanner contrast \(extraContrast) fell below AAA on \(look.chromeId)"
      )

      let helpTitleContrast = contrastRatio(theme.palette.inkPrimary, theme.palette.vellumSheet)
      #expect(
        helpTitleContrast >= 7.0,
        "Horseshoe tier node primary contrast \(helpTitleContrast) fell below AAA on \(look.chromeId)"
      )

      let helpSecondaryContrast = contrastRatio(
        theme.palette.inkSecondary, theme.palette.vellumSheet)
      #expect(
        helpSecondaryContrast >= 7.0,
        "Horseshoe tier node secondary contrast \(helpSecondaryContrast) fell below AAA on \(look.chromeId)"
      )

      let secondaryTicketContrast = contrastRatio(
        theme.palette.inkPrimary, theme.palette.vellumElevated)
      #expect(
        secondaryTicketContrast >= 7.0,
        "BroadsheetButtonLabel secondary ticket contrast \(secondaryTicketContrast) fell below AAA on \(look.chromeId)"
      )

      let ledgerActionContrast = contrastRatio(
        theme.palette.youGoldDeep, theme.palette.vellumElevated)
      #expect(
        ledgerActionContrast >= 7.0,
        "BroadsheetLedgerActionLabel contrast \(ledgerActionContrast) fell below AAA on \(look.chromeId)"
      )
    }

    // GazetteClippingCard always renders dark archival inks & daylight party pigments on archivalLinen
    let paper = DebateCurtainPalette.archivalLinen
    #expect(contrastRatio(paper.inkPrimary, paper.fabricBase) >= 10.0)
    #expect(contrastRatio(paper.inkSecondary, paper.fabricBase) >= 7.0)
    #expect(contrastRatio(paper.inkError, paper.fabricBase) >= 7.0)
    #expect(contrastRatio(paper.inkOrnament, paper.fabricBase) >= 7.0)

    for party in PoliticalPartyCatalog.all {
      let daylight = PartyColorPalette.resolveMatchup(
        yourPartyId: party.id,
        opponentPartyId: party.id,
        isDarkChrome: false,
        isDarkDial: false
      )
      for pigment in [daylight.you.fill, daylight.opponent.fill] {
        // Delta badge text (#FAF7F0 archival highlight) on party fill stays WCAG AAA (>= 7.0:1)
        let badgeContrast = contrastRatio(paper.fabricHighlight, pigment)
        #expect(
          badgeContrast >= 7.0,
          "Clipping delta badge contrast \(badgeContrast) fell below AAA for party \(party.id)"
        )
        // Accent stripe / icon on archival paper stays bold and legible (>= 5.5:1)
        let accentOnPaper = contrastRatio(pigment, paper.fabricBase)
        #expect(
          accentOnPaper >= 5.5,
          "Clipping party accent contrast \(accentOnPaper) too faint for party \(party.id)"
        )
      }
    }
  }

  // MARK: - Build 3: Beat 2 Auto-Advance, Online opensAt Sync, Stage Gags & Atomic Head Auto-Pair

  @Test(
    "Beat 2 auto-advances after 2.8s (3.4s on climax/final turn), reports countdown fraction, and supports early tap without double-advance"
  )
  func beat2AutoAdvanceAndEarlyTap() async throws {
    let gate = SleepGate()
    let audio = SilentSoundPlayer()
    let driver = ChoreographyStubDriver()
    let now = ContinuousClock.now
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: audio,
      focusGuardDuration: .zero,
      revealOpeningBeatDuration: .milliseconds(1_050),
      revealVerdictGuardDuration: .milliseconds(350),
      revealVerdictAutoAdvanceDuration: .milliseconds(2_800),
      revealClimaxAutoAdvanceDuration: .milliseconds(3_400),
      revealSleep: { await gate.sleep($0) },
      nowProvider: { now },
      driver: driver
    )
    let (standardTurn, board1) = makeResolution(
      turnIndex: 0,
      yourMove: .radical,
      opponentMove: .liberal,
      yourDeltaHalfPoints: 10,
      opponentDeltaHalfPoints: -10,
      yourTotalHalfPoints: 110,
      opponentTotalHalfPoints: 90,
      resolutionKind: .standardWin
    )

    driver.emit(.started(board1))
    driver.emit(.resolved(standardTurn, board1))
    try await waitForSleepCall(gate, expectedTotal: 1)
    #expect(await gate.durations() == [.milliseconds(1_050)])

    // Transition to Beat 2 -> schedules 2.8s Beat 2 auto-advance
    await gate.release(token: 0)
    try await waitForSleepCall(gate, expectedTotal: 2)
    #expect(model.revealBeat == .verdict)
    #expect(model.isVerdictAutoAdvancing == true)
    #expect(await gate.durations()[1] == .milliseconds(2_800))
    #expect(model.verdictAutoAdvanceRemainingFraction(at: now) == 1.0)
    #expect(
      abs(model.verdictAutoAdvanceRemainingFraction(at: now + .milliseconds(1_400)) - 0.5) < 0.01
    )

    // Letting Beat 2 auto-advance timer fire closes reveal hands-free
    await gate.release(token: 1)
    for _ in 0..<40 where model.isRevealingTurn {
      await Task.yield()
    }
    #expect(model.isRevealingTurn == false)
    #expect(model.isVerdictAutoAdvancing == false)

    // Final-turn climax (Poll Sweep + MatchEnding) uses 3.4s dwell and auto-advances straight to .result
    let (sweepTurn, board2) = makeResolution(
      turnIndex: 4,
      yourMove: .radical,
      opponentMove: .liberal,
      yourDeltaHalfPoints: 14,
      opponentDeltaHalfPoints: -14,
      yourTotalHalfPoints: 200,
      opponentTotalHalfPoints: 0,
      resolutionKind: .standardWin
    )
    driver.emit(.resolved(sweepTurn, board2))
    driver.emit(
      .finished(
        MatchEnding(
          outcome: .youWon,
          endReason: .completed,
          yourTotalHalfPoints: 200,
          opponentTotalHalfPoints: 0
        )
      )
    )
    try await waitForSleepCall(gate, expectedTotal: 3)
    model.skipToVerdictBeat()
    try await waitForSleepCall(gate, expectedTotal: 4)
    #expect(await gate.durations()[3] == .milliseconds(3_400))
    #expect(model.screen == .debate)

    await gate.release(token: 3)
    for _ in 0..<40 where model.screen != .result {
      await Task.yield()
    }
    #expect(model.screen == .result)
    #expect(model.isRevealingTurn == false)
  }

  @Test(
    "Online Beat 2 syncs to server deadline.opensAt and pauses cleanly when assistive navigation (VoiceOver) is active"
  )
  func beat2OnlineOpensAtSyncAndVoiceOverPause() async throws {
    let gate = SleepGate()
    let onlineDriver = ChoreographyStubDriver()
    let now = ContinuousClock.now
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      focusGuardDuration: .zero,
      revealOpeningBeatDuration: .zero,
      revealVerdictGuardDuration: .milliseconds(350),
      revealVerdictAutoAdvanceDuration: .milliseconds(2_800),
      revealClimaxAutoAdvanceDuration: .milliseconds(3_400),
      revealSleep: { await gate.sleep($0) },
      nowProvider: { now },
      onlineDriver: onlineDriver
    )
    model.startOnlineMatch()

    // 1. Server opens next turn in 1.6s -> Beat 2 auto-advance clamps to 1.6s so shot clock stays full
    let (res1, baseBoard) = makeResolution(turnIndex: 0)
    let onlineBoardOpeningSoon = MatchBoard(
      visibleState: baseBoard.visibleState,
      rules: .v6Online,
      opponentLook: baseBoard.opponentLook,
      opponentName: "Rival",
      deadline: TurnDeadline(
        turnIndex: 1,
        opensAt: now + .milliseconds(1_600),
        closesAt: now + .seconds(21),
        limitMs: 20_000
      ),
      isOnline: true,
      stage: baseBoard.stage
    )
    onlineDriver.emit(.started(onlineBoardOpeningSoon))
    onlineDriver.emit(.resolved(res1, onlineBoardOpeningSoon))
    try await waitForSleepCall(gate, expectedTotal: 1)
    #expect(await gate.durations()[0] == .milliseconds(1_600))

    // Enabling VoiceOver mid-Beat-2 cancels auto-advance so screen-reader users aren't interrupted
    model.setAssistiveNavigation(true)
    #expect(model.isVerdictAutoAdvancing == false)
    await gate.release(token: 0)
    for _ in 0..<20 { await Task.yield() }
    #expect(model.isRevealingTurn == true)
    model.advanceAfterReveal()
    #expect(model.isRevealingTurn == false)

    // 2. While VoiceOver remains ON, subsequent Beat 2 verdicts never schedule auto-advance
    onlineDriver.emit(.resolved(res1, onlineBoardOpeningSoon))
    for _ in 0..<20 { await Task.yield() }
    #expect(model.isRevealingTurn == true)
    #expect(model.isVerdictAutoAdvancing == false)
    #expect((await gate.durations()).count == 1)
    model.advanceAfterReveal()

    // 3. Turning VoiceOver OFF when deadline.opensAt for the next turn has already elapsed caps dwell at 1.8s
    model.setAssistiveNavigation(false)
    let (res2, _) = makeResolution(turnIndex: 1)
    let onlineBoardAlreadyOpen = MatchBoard(
      visibleState: baseBoard.visibleState,
      rules: .v6Online,
      opponentLook: baseBoard.opponentLook,
      opponentName: "Rival",
      deadline: TurnDeadline(
        turnIndex: 2,
        opensAt: now - .milliseconds(500),
        closesAt: now + .seconds(19),
        limitMs: 20_000
      ),
      isOnline: true,
      stage: baseBoard.stage
    )
    onlineDriver.emit(.resolved(res2, onlineBoardAlreadyOpen))
    try await waitForSleepCall(gate, expectedTotal: 2)
    #expect(await gate.durations()[1] == .milliseconds(1_800))
  }

  @Test(
    "v10 Wave 1 activeRevealStageGag and stageGagTriggerCount fire on Poll Sweep, Conviction Clash, Authentic Mirror, and Flip-Flop"
  )
  func stageGagTriggersMatchClimaxVerdicts() {
    let driver = ChoreographyStubDriver()
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      focusGuardDuration: .zero,
      revealOpeningBeatDuration: .zero,
      revealVerdictAutoAdvanceDuration: .zero,
      revealClimaxAutoAdvanceDuration: .zero,
      driver: driver
    )

    // Ordinary win -> no stage gag
    let (ordinary, board) = makeResolution(resolutionKind: .standardWin)
    driver.emit(.started(board))
    driver.emit(.resolved(ordinary, board))
    #expect(model.activeRevealStageGag == nil)
    #expect(model.stageGagTriggerCount == 0)

    // Conviction Clash -> .convictionClash Oak Gavel
    let (clash, board2) = makeResolution(turnIndex: 1, resolutionKind: .convictionClash)
    driver.emit(.resolved(clash, board2))
    #expect(model.activeRevealStageGag == .convictionClash)
    #expect(model.stageGagTriggerCount == 1)

    // Flip-Flop -> .flipFlop Tomato Splat
    let (flip, board3) = makeResolution(
      turnIndex: 2, yourMoveWasFlipFlop: true, resolutionKind: .standardWin)
    driver.emit(.resolved(flip, board3))
    #expect(model.activeRevealStageGag == .flipFlop)
    #expect(model.stageGagTriggerCount == 2)

    // Authentic Mirror -> .authenticMirror Gilded Halo
    let (mirror, board4) = makeResolution(
      turnIndex: 3, yourMove: .liberal, opponentMove: .liberal, resolutionKind: .authenticMirror)
    driver.emit(.resolved(mirror, board4))
    #expect(model.activeRevealStageGag == .authenticMirror)
    #expect(model.stageGagTriggerCount == 3)

    // 100% Poll Sweep -> .pollSweep EXTRA! Broadsheet Scraps
    let (sweep, board5) = makeResolution(
      turnIndex: 4, yourTotalHalfPoints: 200, opponentTotalHalfPoints: 0,
      resolutionKind: .standardWin)
    driver.emit(.resolved(sweep, board5))
    #expect(model.activeRevealStageGag == .pollSweep)
    #expect(model.stageGagTriggerCount == 4)
  }

  @Test(
    "MatchFlowModel.selectPart atomically auto-pairs native head sub-features with a single wheelClick and single persistence save"
  )
  func atomicHeadSwapAutoPairFiresSingleClickAndSave() throws {
    final class CountingProfileStore: CandidateProfileStoring {
      private let inner = InMemoryCandidateProfileStore()
      var saveLookCalls = 0
      func loadLook(accountKey: String) throws(CandidateProfileError) -> CandidateLook? {
        try inner.loadLook(accountKey: accountKey)
      }
      func saveLook(_ look: CandidateLook, accountKey: String) throws(CandidateProfileError) {
        saveLookCalls += 1
        try inner.saveLook(look, accountKey: accountKey)
      }
      func loadStageLook(accountKey: String) throws(CandidateProfileError) -> StageLook? {
        try inner.loadStageLook(accountKey: accountKey)
      }
      func saveStageLook(_ stageLook: StageLook, accountKey: String) throws(CandidateProfileError) {
        try inner.saveStageLook(stageLook, accountKey: accountKey)
      }
      func loadBaseProfile(
        accountKey: String
      ) throws(CandidateProfileError) -> CategoryBaseProfile? {
        try inner.loadBaseProfile(accountKey: accountKey)
      }
      func saveBaseProfile(
        _ profile: CategoryBaseProfile,
        accountKey: String
      ) throws(CandidateProfileError) {
        try inner.saveBaseProfile(profile, accountKey: accountKey)
      }
      func loadPartyId(accountKey: String) -> String? {
        inner.loadPartyId(accountKey: accountKey)
      }
      func savePartyId(_ partyId: String, accountKey: String) {
        inner.savePartyId(partyId, accountKey: accountKey)
      }
      func loadHasCompletedFirstTurn(accountKey: String) -> Bool {
        inner.loadHasCompletedFirstTurn(accountKey: accountKey)
      }
      func saveHasCompletedFirstTurn(_ completed: Bool, accountKey: String) {
        inner.saveHasCompletedFirstTurn(completed, accountKey: accountKey)
      }
      func clear(accountKey: String) {
        inner.clear(accountKey: accountKey)
      }
    }

    let store = CountingProfileStore()
    let audio = SilentSoundPlayer()
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: store,
      soundPlayer: audio
    )
    model.applyArchetypePreset(
      try #require(CandidateLook.archetypePresets.first(where: { $0.id == "elephant_pomp" }))
    )
    model.updateItemMastery(["ears:elephant_fans": 15])
    model.selectSlotColor(0x2855C7, for: .ears)
    let savesBefore = store.saveLookCalls
    let clicksBefore = audio.playedCues.filter { $0 == .wheelClick }.count

    model.selectPart("equine", for: .head)

    #expect(model.playerLook.head == "equine")
    #expect(model.playerLook.ears == "donkey_ears")
    #expect(model.playerLook.nose == "equine_nostrils")
    #expect(model.playerLook.mouth == "donkey_buck")
    #expect(model.playerLook.tintRGB(for: .ears) == nil)
    #expect(store.saveLookCalls == savesBefore + 1)
    #expect(audio.playedCues.filter { $0 == .wheelClick }.count == clicksBefore + 1)
    // Verify locked Pass preview head swap updates customizerPreviewLook without persisting playerLook
    let lockedHat = try #require(
      CosmeticCatalog.allItems.first { $0.slot == .hat && $0.unlock.seasonId != nil }
    )
    let savesAfterOwned = store.saveLookCalls
    let clicksAfterOwned = audio.playedCues.filter { $0 == .wheelClick }.count
    model.selectPart(lockedHat.id, for: .hat)
    #expect(store.saveLookCalls == savesAfterOwned)
    #expect(audio.playedCues.filter { $0 == .wheelClick }.count == clicksAfterOwned + 1)
    #expect(model.customizerPreviewLook?.hat == lockedHat.id)
    #expect(model.playerLook.hat != lockedHat.id)
  }

  // MARK: - Build 3: 5 Newspaper Gamified Moments & Option A Escalation CTA Contrast

  @Test(
    "Result ink stamps map outcomes cleanly and updatePassEntitlements guards unseeded loads, same-level fills, and multi-level jumps"
  )
  func resultInkStampsAndPassRewardCoupon() throws {
    let driver = ChoreographyStubDriver()
    let season = PassCatalog.season1
    let lv1Threshold = season.levelThresholds[0]
    let lv3Threshold = season.levelThresholds[2]
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      focusGuardDuration: .zero,
      revealOpeningBeatDuration: .zero,
      revealVerdictAutoAdvanceDuration: .zero,
      revealClimaxAutoAdvanceDuration: .zero,
      driver: driver
    )

    // 1. An unseeded initial load arriving while already on .result must NOT fabricate a fake coupon
    let (_, board) = makeResolution()
    driver.emit(.started(board))
    driver.emit(
      .finished(
        MatchEnding(
          outcome: .youWon,
          endReason: .completed,
          yourTotalHalfPoints: 148,
          opponentTotalHalfPoints: 52
        )
      )
    )
    #expect(model.screen == .result)
    #expect(model.resultStampText == "LANDSLIDE!")
    #expect(model.playerPose == .dancing)
    #expect(model.opponentPose == .defeated)

    model.updatePassEntitlements([
      season.id: PassEntitlement(
        seasonId: season.id,
        ownsPass: false,
        ownsCompletion: false,
        earnedPoints: max(0, lv1Threshold - 30)
      )
    ])
    #expect(model.latestPassReward == nil)

    // 2. Same-level progress awards partial bar without level-up
    model.updatePassEntitlements([
      season.id: PassEntitlement(
        seasonId: season.id,
        ownsPass: false,
        ownsCompletion: false,
        earnedPoints: max(0, lv1Threshold - 10)
      )
    ])
    let partial = try #require(model.latestPassReward)
    #expect(partial.pointsGained == 20)
    #expect(partial.didLevelUp == false)
    #expect(partial.newProgressFraction > partial.previousProgressFraction)
    #expect(partial.newProgressFraction < 1.0)

    // 3. Level 0 -> 1 awards full emerald bar (newProgressFraction == 1.0) and level-1 unlocks
    model.updatePassEntitlements([
      season.id: PassEntitlement(
        seasonId: season.id,
        ownsPass: false,
        ownsCompletion: false,
        earnedPoints: lv1Threshold + 10
      )
    ])
    let reward = try #require(model.latestPassReward)
    #expect(reward.pointsGained == 20)
    #expect(reward.previousLevel == 0)
    #expect(reward.newLevel == 1)
    #expect(reward.didLevelUp == true)
    #expect(reward.previousProgressFraction == 0.0)
    #expect(reward.newProgressFraction == 1.0)
    #expect(reward.ownsPass == false)
    #expect(!reward.unlockedTitles.isEmpty)

    // 4. Purchasing the pass while coupon is active updates ownsPass live without fabricating points
    model.updatePassEntitlements([
      season.id: PassEntitlement(
        seasonId: season.id,
        ownsPass: true,
        ownsCompletion: false,
        earnedPoints: lv1Threshold + 10
      )
    ])
    #expect(model.latestPassReward?.ownsPass == true)
    #expect(model.latestPassReward?.pointsGained == 20)

    // 5. Multi-level jump (Level 1 -> Level 3) collects unlocks across BOTH Level 2 and Level 3
    model.updatePassEntitlements([
      season.id: PassEntitlement(
        seasonId: season.id,
        ownsPass: true,
        ownsCompletion: false,
        earnedPoints: lv3Threshold + 5
      )
    ])
    let multi = try #require(model.latestPassReward)
    #expect(multi.previousLevel == 1)
    #expect(multi.newLevel == 3)
    #expect(multi.didLevelUp == true)
    #expect(multi.newProgressFraction == 1.0)
    let lv2Expected = CosmeticCatalog.allItems.first {
      $0.unlock.seasonId == season.id && $0.unlock.level == 2
    }?.displayName
    if let lv2Expected {
      #expect(multi.unlockedTitles.contains(lv2Expected))
    }
    #expect(multi.unlockedTitles.count >= 2)

    // 6. Staged 3-node XP bar math across all milestone cases (LV 0, 0->1, 3->4, multi-level, same-level, capstone)
    let lv0Same = MatchFlowModel.makePassRewardSummary(
      previousPoints: max(1, lv1Threshold / 4),
      newPoints: max(2, (lv1Threshold * 3) / 4),
      ownsPass: false,
      season: season
    )
    #expect(lv0Same.stagedTrack.leftLevel == 0)
    #expect(lv0Same.stagedTrack.midLevel == 1)
    #expect(lv0Same.stagedTrack.rightLevel == 2)
    #expect(lv0Same.stagedTrack.priorFraction < lv0Same.stagedTrack.newFraction)
    #expect(lv0Same.stagedTrack.newFraction < 0.5)
    #expect(!lv0Same.nextLevelUnlockTitles.isEmpty)

    let lv0to1 = MatchFlowModel.makePassRewardSummary(
      previousPoints: 0, newPoints: season.levelThresholds[0] + 20, ownsPass: false, season: season)
    #expect(lv0to1.stagedTrack.leftLevel == 0)
    #expect(lv0to1.stagedTrack.midLevel == 1)
    #expect(lv0to1.stagedTrack.rightLevel == 2)
    #expect(lv0to1.stagedTrack.newFraction >= 0.53)
    #expect(lv0to1.stagedTrack.newFraction > lv0to1.stagedTrack.priorFraction)

    let lv4Threshold = season.levelThresholds[3]
    let regressedPoints = MatchFlowModel.makePassRewardSummary(
      previousPoints: lv4Threshold + 200,
      newPoints: lv4Threshold + 100,
      ownsPass: true,
      season: season
    )
    #expect(regressedPoints.stagedTrack.newFraction >= regressedPoints.stagedTrack.priorFraction)

    let emptySeason = PassMatchRewardSummary(
      seasonId: "empty",
      previousPoints: 10,
      newPoints: 50,
      previousLevel: 0,
      newLevel: 0,
      maxLevel: 1,
      levelThresholds: [],
      unlockedTitles: [],
      ownsPass: false,
      currentLevelFloorPoints: 0,
      nextLevelThresholdPoints: nil
    )
    #expect(emptySeason.stagedTrack.priorFraction == 0.0)
    #expect(emptySeason.stagedTrack.newFraction == 0.0)

    let lv3to4 = MatchFlowModel.makePassRewardSummary(
      previousPoints: lv4Threshold - 40, newPoints: lv4Threshold + 60, ownsPass: true,
      season: season)
    #expect(lv3to4.stagedTrack.leftLevel == 3)
    #expect(lv3to4.stagedTrack.midLevel == 4)
    #expect(lv3to4.stagedTrack.rightLevel == 5)
    #expect(lv3to4.stagedTrack.priorFraction > 0.4)
    #expect(lv3to4.stagedTrack.priorFraction < 0.5)
    #expect(lv3to4.stagedTrack.newFraction > 0.5)
    #expect(!lv3to4.nextLevelUnlockTitles.isEmpty)

    let sameLv4 = MatchFlowModel.makePassRewardSummary(
      previousPoints: lv4Threshold + 100, newPoints: lv4Threshold + 200, ownsPass: true,
      season: season)
    #expect(sameLv4.stagedTrack.leftLevel == 4)
    #expect(sameLv4.stagedTrack.midLevel == 5)
    #expect(sameLv4.stagedTrack.rightLevel == 6)
    #expect(sameLv4.stagedTrack.priorFraction < sameLv4.stagedTrack.newFraction)
    #expect(sameLv4.stagedTrack.newFraction < 0.5)

    let maxPts = season.capstonePoints
    let capstone = MatchFlowModel.makePassRewardSummary(
      previousPoints: maxPts - 50, newPoints: maxPts + 50, ownsPass: true, season: season)
    #expect(capstone.stagedTrack.leftLevel == season.maxLevel - 2)
    #expect(capstone.stagedTrack.midLevel == season.maxLevel - 1)
    #expect(capstone.stagedTrack.rightLevel == season.maxLevel)
    #expect(capstone.stagedTrack.priorFraction > 0.9)
    #expect(capstone.stagedTrack.newFraction == 1.0)
    #expect(capstone.nextLevelUnlockTitles.isEmpty)

    let penultimate = MatchFlowModel.makePassRewardSummary(
      previousPoints: maxPts - 900, newPoints: maxPts - 800, ownsPass: true, season: season)
    #expect(penultimate.stagedTrack.leftLevel == season.maxLevel - 2)
    #expect(penultimate.stagedTrack.midLevel == season.maxLevel - 1)
    #expect(penultimate.stagedTrack.rightLevel == season.maxLevel)
    #expect(penultimate.stagedTrack.priorFraction > 0.5)
    #expect(penultimate.stagedTrack.newFraction > penultimate.stagedTrack.priorFraction)
    #expect(penultimate.stagedTrack.newFraction < 1.0)

    // 7. Result overlays (Season Pass info & Double Down hint) open/dismiss, refuse silent swap, and tear down cleanly
    model.openResultPassInfo()
    #expect(model.activeResultOverlay == .passInfo)
    model.openResultRematchHint()
    #expect(model.activeResultOverlay == .passInfo)
    model.dismissResultOverlay()
    #expect(model.activeResultOverlay == nil)
    model.openResultRematchHint()
    #expect(model.activeResultOverlay == .rematchHint)
    model.dismissResultOverlay()
    #expect(model.activeResultOverlay == nil)

    let leavesBefore = driver.leaveCalls
    model.openResultPassInfo()
    #expect(model.activeResultOverlay == .passInfo)
    model.openCustomizer()
    #expect(model.screen == .customizer)
    #expect(model.activeResultOverlay == nil)
    #expect(model.latestPassReward == nil)
    #expect(driver.leaveCalls == leavesBefore + 1)

    // playAgain() / startMatch() also clear any active result overlay before clearing latestPassReward
    driver.emit(.started(board))
    driver.emit(
      .finished(
        MatchEnding(
          outcome: .youWon,
          endReason: .completed,
          yourTotalHalfPoints: 148,
          opponentTotalHalfPoints: 52
        )
      )
    )
    model.openResultRematchHint()
    #expect(model.activeResultOverlay == .rematchHint)
    model.playAgain()
    #expect(model.activeResultOverlay == nil)
    #expect(model.latestPassReward == nil)

    // Starting a new match while an overlay is open also clears both overlay and coupon cleanly
    driver.emit(.started(board))
    driver.emit(
      .finished(
        MatchEnding(
          outcome: .youWon,
          endReason: .completed,
          yourTotalHalfPoints: 148,
          opponentTotalHalfPoints: 52
        )
      )
    )
    model.openResultRematchHint()
    #expect(model.activeResultOverlay == .rematchHint)
    model.startMatch()
    #expect(model.latestPassReward == nil)
    #expect(model.activeResultOverlay == nil)
  }

  @Test(
    "Online Beat 2 auto-advance ignores stale deadlines from the resolved turn and uses full base duration"
  )
  func onlineBeat2IgnoresStaleTurnDeadline() async throws {
    let gate = SleepGate()
    let onlineDriver = ChoreographyStubDriver()
    let now = ContinuousClock.now
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      focusGuardDuration: .zero,
      revealOpeningBeatDuration: .zero,
      revealVerdictGuardDuration: .zero,
      revealVerdictAutoAdvanceDuration: .milliseconds(2_800),
      revealClimaxAutoAdvanceDuration: .milliseconds(3_400),
      revealSleep: { await gate.sleep($0) },
      nowProvider: { now },
      onlineDriver: onlineDriver
    )
    model.startOnlineMatch()
    let (resolution, baseBoard) = makeResolution(turnIndex: 0)
    // Deadline still points to turnIndex == resolution.turnIndex (stale!), not resolution.turnIndex + 1
    let staleBoard = MatchBoard(
      visibleState: baseBoard.visibleState,
      rules: .v6Online,
      opponentLook: baseBoard.opponentLook,
      opponentName: "Rival",
      deadline: TurnDeadline(
        turnIndex: resolution.turnIndex,
        opensAt: now + .milliseconds(900),
        closesAt: now + .seconds(21),
        limitMs: 20_000
      ),
      isOnline: true,
      stage: baseBoard.stage
    )
    onlineDriver.emit(.started(staleBoard))
    onlineDriver.emit(.resolved(resolution, staleBoard))

    try await waitForSleepCall(gate, expectedTotal: 1)
    let durations = await gate.durations()
    #expect(durations.first == .milliseconds(2_800))
  }

  @Test(
    "Rematch Escalation Extra Masthead flashes on Double Down 2x and REALPOLITIK 3x, auto-dismisses, and yields to Election Splash"
  )
  func rematchEscalationMastheadFlashLifecycle() async throws {
    let gate = SleepGate()
    let driver = ChoreographyStubDriver()
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      focusGuardDuration: .zero,
      revealOpeningBeatDuration: .zero,
      revealVerdictAutoAdvanceDuration: .zero,
      revealClimaxAutoAdvanceDuration: .zero,
      rematchEscalationFlashDuration: .milliseconds(1_250),
      revealSleep: { await gate.sleep($0) },
      driver: driver
    )
    let (_, baseBoard) = makeResolution()

    // 1. Double Down 2x triggers EXTRA! DOUBLE DOWN masthead and auto-dismisses
    let ddBoard = MatchBoard(
      visibleState: baseBoard.visibleState,
      rules: .v6Offline,
      opponentLook: baseBoard.opponentLook,
      opponentName: "Rival",
      stage: baseBoard.stage,
      series: VisibleRematchSeries(
        seriesId: "test-dd",
        stage: .doubleDown,
        gameNumber: 2,
        stakesMultiplier: 2,
        yourWins: 1,
        opponentWins: 0,
        draws: 0,
        nextAvailableStage: nil
      )
    )
    driver.emit(.started(ddBoard))
    try await waitForSleepCall(gate, expectedTotal: 1)
    #expect(model.rematchEscalationKicker == "EXTRA! DOUBLE DOWN")
    #expect(model.rematchEscalationTitle == "2× STAKES REMATCH")
    #expect(model.isRematchEscalationRealpolitik == false)

    await gate.release(token: 0)
    for _ in 0..<40 where model.rematchEscalationTitle != nil {
      await Task.yield()
    }
    #expect(model.rematchEscalationTitle == nil)

    // 2. REALPOLITIK 3x triggers red Special Edition masthead and supports early manual dismiss
    let rpBoard = MatchBoard(
      visibleState: baseBoard.visibleState,
      rules: .v6Offline,
      opponentLook: baseBoard.opponentLook,
      opponentName: "Rival",
      stage: baseBoard.stage,
      series: VisibleRematchSeries(
        seriesId: "test-rp",
        stage: .realpolitik,
        gameNumber: 3,
        stakesMultiplier: 3,
        yourWins: 1,
        opponentWins: 1,
        draws: 0,
        nextAvailableStage: nil
      )
    )
    driver.emit(.started(rpBoard))
    try await waitForSleepCall(gate, expectedTotal: 2)
    #expect(model.rematchEscalationTitle == "REALPOLITIK 3×")
    #expect(model.isRematchEscalationRealpolitik == true)
    model.dismissRematchEscalationFlash()
    #expect(model.rematchEscalationTitle == nil)
  }

  @Test(
    "Post-Quiz Party Charter Wax-Seal Stamp shows ADMITTED seal on confirm, honors Reduce Motion, and cancels cleanly on exit"
  )
  func postQuizPartyCharterWaxSealCeremony() async throws {
    let gate = SleepGate()
    let audio = SilentSoundPlayer()
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: audio,
      partyCharterStampDuration: .milliseconds(650),
      revealSleep: { await gate.sleep($0) }
    )
    model.openAlignmentQuiz()
    for _ in 0..<model.quizQuestions.count {
      model.selectQuizAnswer(.radical)
      model.advanceQuiz()
    }
    #expect(model.screen == .quizResult)

    model.confirmPartySelectionAndFinishQuiz(withCharterStamp: true)
    try await waitForSleepCall(gate, expectedTotal: 1)
    #expect(model.screen == .quizResult)
    #expect(model.admittedPartyCharterId == model.playerPartyId)
    #expect(model.hasCompletedQuiz == true)

    // Second tap during stamp dwell is safely ignored (no duplicate fanfare or sleep)
    let fanfaresBefore = audio.playedCues.filter { $0 == .victoryFanfare }.count
    model.confirmPartySelectionAndFinishQuiz(withCharterStamp: true)
    #expect(audio.playedCues.filter { $0 == .victoryFanfare }.count == fanfaresBefore)
    #expect((await gate.durations()).count == 1)

    await gate.release(token: 0)
    for _ in 0..<40 where model.screen != .home {
      await Task.yield()
    }
    #expect(model.screen == .home)
    #expect(model.admittedPartyCharterId == nil)

    // Reduce Motion collapses the 650ms stamp dwell straight to .home
    model.setReduceMotion(true)
    model.openAlignmentQuiz()
    for _ in 0..<model.quizQuestions.count {
      model.selectQuizAnswer(.liberal)
      model.advanceQuiz()
    }
    model.confirmPartySelectionAndFinishQuiz(withCharterStamp: true)
    #expect(model.screen == .home)
    #expect(model.admittedPartyCharterId == nil)
  }

  @Test(
    "Practice Setup modal opens from Home, switches AI strategies, and dismisses cleanly on Cancel or Start"
  )
  func practiceSetupModalLifecycleAndStrategies() {
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer()
    )
    #expect(model.screen == .home)
    #expect(model.isShowingPracticeSetup == false)

    for strategy in ComputerStrategy.allCases {
      #expect(!model.strategyDisplayName(strategy).isEmpty)
      #expect(!model.strategySummary(strategy).isEmpty)
    }

    model.openPracticeSetup()
    #expect(model.isShowingPracticeSetup == true)
    model.selectStrategy(.loyal)
    #expect(model.selectedStrategy == .loyal)
    model.dismissPracticeSetup()
    #expect(model.isShowingPracticeSetup == false)

    model.openPracticeSetup()
    #expect(model.isShowingPracticeSetup == true)
    model.startMatch()
    #expect(model.isShowingPracticeSetup == false)
    #expect(model.screen == .debate)

    // Opening Practice Setup off-home is ignored cleanly
    model.openPracticeSetup()
    #expect(model.isShowingPracticeSetup == false)
  }

  @Test(
    "Option C Velvet Theater Red core CTA, Marquee Gold escalation CTA, destructive CTA, and rubber ink stamps meet WCAG AAA across all 3 chromes"
  )
  func escalationButtonAndInkStampContrastMeetAAA() {
    let chromes = [
      StageCatalog.fineCottonChromeId,
      StageCatalog.parchmentGildedChromeId,
      StageCatalog.velvetPlaybillChromeId,
    ]
    for chromeId in chromes {
      let look = StageLook(
        themeId: StageCatalog.standardBroadsheetId,
        chromeId: chromeId
      )
      let theme = SurrealpolitikTheme.resolve(for: look)
      let primaryContrast = contrastRatio(
        theme.palette.primaryActionInk, theme.palette.primaryActionFill
      )
      #expect(
        primaryContrast >= 7.0,
        "BroadsheetButtonRole.primary contrast \(primaryContrast) fell below AAA on \(chromeId)"
      )
      let escalationContrast = contrastRatio(
        theme.palette.escalationActionInk, theme.palette.escalationActionFill
      )
      #expect(
        escalationContrast >= 7.0,
        "BroadsheetButtonRole.escalation contrast \(escalationContrast) fell below AAA on \(chromeId)"
      )
      let destructiveContrast = contrastRatio(
        theme.palette.destructiveActionInk, theme.palette.destructiveActionFill
      )
      #expect(
        destructiveContrast >= 7.0,
        "BroadsheetButtonRole.destructive contrast \(destructiveContrast) fell below AAA on \(chromeId)"
      )
      let levelUpBadgeContrast = contrastRatio(theme.palette.inkOnDark, theme.palette.winEmerald)
      #expect(
        levelUpBadgeContrast >= 7.0,
        "LEVEL UP! emerald badge contrast \(levelUpBadgeContrast) fell below AAA on \(chromeId)"
      )
      for stampTint in [
        theme.palette.winEmerald,
        theme.palette.loseCrimson,
        theme.palette.youGoldDeep,
      ] {
        let stampContrast = contrastRatio(stampTint, theme.palette.vellumElevated)
        #expect(
          stampContrast >= 7.0,
          "BroadsheetInkStampBadge contrast \(stampContrast) fell below AAA on \(chromeId)"
        )
      }
    }
  }

  private func contrastRatio(_ lhs: Color, _ rhs: Color) -> Double {
    let l1 = relativeLuminance(lhs)
    let l2 = relativeLuminance(rhs)
    let lighter = max(l1, l2)
    let darker = min(l1, l2)
    return (lighter + 0.05) / (darker + 0.05)
  }

  private func relativeLuminance(_ color: Color) -> Double {
    var r: CGFloat = 0
    var g: CGFloat = 0
    var b: CGFloat = 0
    var a: CGFloat = 0
    UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
    func linearize(_ channel: CGFloat) -> Double {
      let c = Double(channel)
      return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b)
  }
}

@MainActor
private final class ChoreographyStubDriver: MatchDriving {
  private var onUpdate: (@MainActor (MatchUpdate) -> Void)?
  private(set) var leaveCalls: Int = 0

  func attach(_ onUpdate: @escaping @MainActor (MatchUpdate) -> Void) {
    self.onUpdate = onUpdate
  }

  func begin(_ request: MatchRequest) {}
  func submit(turnIndex: Int, ideology: Ideology) {}
  func leave() { leaveCalls += 1 }

  func emit(_ update: MatchUpdate) {
    onUpdate?(update)
  }
}
