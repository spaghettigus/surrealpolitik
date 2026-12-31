import GameClient
import GameCore
import Testing

@testable import GameUI

@Suite("rpglms Shuffle-Bag Soundtrack, Key-Matched Bell Tones & Broadsheet Launch Splash")
@MainActor
struct AudioPlaylistAndBroadsheetSplashTests {
  @Test(
    "DebatePlaylistShuffleBag plays every track before repeating and never repeats across boundaries"
  )
  func shuffleBagCoversAllTracksWithZeroBoundaryRepeats() {
    var bag = DebatePlaylistShuffleBag(seed: 1926)
    let pool = MusicTrack.debatePlaylist
    #expect(pool.count >= 4)

    var previous: MusicTrack?
    for cycle in 0..<25 {
      var seen: Set<MusicTrack> = []
      for _ in 0..<pool.count {
        let track = bag.next()
        #expect(track != previous, "Back-to-back repeat on cycle \(cycle): \(track)")
        seen.insert(track)
        previous = track
      }
      #expect(seen == Set(pool), "Cycle \(cycle) missed debate tracks")
    }
  }

  @Test(
    "Selection bell degrees are distinct across all 5 ideologies and result phrases follow pitch contour"
  )
  func bellPitchContoursAndDistinctSelectionDegrees() {
    // All 5 ideologies map to 5 distinct pentatonic scale degrees
    let degrees = Ideology.allCases.map { BellPitchMapping.selectionDegree(for: $0) }
    #expect(Set(degrees).count == Ideology.allCases.count)

    // Correct phrase strictly ascends in MIDI pitch across every musical key; incorrect strictly descends
    for key in MusicalKey.allCases {
      let correctMidi = BellPitchMapping.correctResultPhrase.map {
        key.midiNote(degree: $0.degree, octave: $0.octave)
      }
      for idx in 1..<correctMidi.count {
        #expect(correctMidi[idx] > correctMidi[idx - 1], "Correct phrase must ascend in \(key)")
      }

      let incorrectMidi = BellPitchMapping.incorrectResultPhrase.map {
        key.midiNote(degree: $0.degree, octave: $0.octave)
      }
      for idx in 1..<incorrectMidi.count {
        #expect(
          incorrectMidi[idx] < incorrectMidi[idx - 1], "Incorrect phrase must descend in \(key)")
      }

      let deadlockMidi = BellPitchMapping.deadlockResultPhrase.map {
        key.midiNote(degree: $0.degree, octave: $0.octave)
      }
      #expect(deadlockMidi.count == 2)
      #expect(deadlockMidi[1] > deadlockMidi[0])
    }
  }

  @Test(
    "MatchFlowModel drives menu bed, no-repeat debate playlist, Practice result bells, and game-over intro"
  )
  func matchFlowAudioLifecycleAndBells() throws {
    let audio = SilentSoundPlayer()
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: audio,
      focusGuardDuration: .zero,
      revealOpeningBeatDuration: .zero
    )

    // Clean launch shows the Front-Page Broadsheet Masthead Launch Splash
    #expect(model.isShowingTitleSplash == true)
    model.dismissTitleSplash()
    #expect(model.isShowingTitleSplash == false)
    #expect(audio.playedCues.contains(.paperRustle))
    #expect(audio.activeMusicTrack == MusicTrack.menuTrack)

    // Dismissing again is a clean no-op
    let cuesAfterFirstDismiss = audio.playedCues.count
    model.dismissTitleSplash()
    #expect(audio.playedCues.count == cuesAfterFirstDismiss)

    // Play consecutive Practice debates -> every debate track plays once before any repeats
    var debateTracks: [MusicTrack] = []
    for _ in 0..<MusicTrack.debatePlaylist.count {
      model.startMatch()
      let track = try #require(model.activeDebateTrack)
      #expect(audio.activeMusicTrack == track)
      #expect(audio.musicRequests.last?.forceRestart == true)
      debateTracks.append(track)
    }
    #expect(Set(debateTracks) == Set(MusicTrack.debatePlaylist))

    // Leaving practice returns smoothly to menu music
    model.leavePracticeMatch()
    #expect(audio.activeMusicTrack == MusicTrack.menuTrack)

    // Start a fresh match and verify dial focus emits the exact mapped scale degree
    model.startMatch()
    let beforeDegrees = audio.playedScaleDegrees.count
    let firstOption = model.availableOptions[0]
    model.tapPinwheelSlice(firstOption)
    #expect(audio.playedScaleDegrees.count == beforeDegrees + 1)
    #expect(
      audio.playedScaleDegrees.last?.degree == BellPitchMapping.selectionDegree(for: firstOption))

    // Practice cast plays ballotStamp and resolves cleanly into one result phrase (no wasted interrupted tonic!)
    let sequencesBeforeCast = audio.playedScaleSequences.count
    let degreesBeforeCast = audio.playedScaleDegrees.count
    model.castFocusedIdeology()
    #expect(model.isRevealingTurn == true)
    #expect(audio.playedCues.contains(.ballotStamp))
    #expect(audio.playedScaleSequences.count == sequencesBeforeCast + 1)

    let resolution = try #require(model.lastResolution)
    let playedPhrase = try #require(audio.playedScaleSequences.last)
    #expect(audio.playedScaleDegrees.count == degreesBeforeCast + playedPhrase.count)
    switch resolution.winner {
    case .you:
      #expect(playedPhrase.map(\.octave) == BellPitchMapping.correctResultPhrase.map(\.octave))
      #expect(playedPhrase.map(\.degree) == BellPitchMapping.correctResultPhrase.map(\.degree))
    case .opponent:
      #expect(playedPhrase.map(\.degree) == BellPitchMapping.incorrectResultPhrase.map(\.degree))
    case .none:
      #expect(playedPhrase.map(\.degree) == BellPitchMapping.deadlockResultPhrase.map(\.degree))
    }

    // Play a full 15-turn match to completion -> Game Over plays mastheadCelebration intro + result bell phrase
    let sequencesBeforeMatchEnd = audio.playedScaleSequences.count
    var guardSteps = 0
    while model.screen != .result && guardSteps < 48 {
      if model.isRevealingTurn {
        model.advanceAfterReveal()
      } else {
        model.castBallot(model.availableOptions[0])
      }
      guardSteps += 1
    }
    #expect(model.screen == .result)
    #expect(audio.activeMusicTrack == MusicTrack.gameOverTrack)
    #expect(audio.musicRequests.last?.track == MusicTrack.gameOverTrack)
    #expect(audio.musicRequests.last?.forceRestart == true)
    #expect(audio.playedScaleSequences.count > sequencesBeforeMatchEnd)

    // Returning home crossfades back to menu music
    model.returnToHome()
    #expect(audio.activeMusicTrack == MusicTrack.menuTrack)
  }

  @Test(
    "All three turn outcomes (win, loss, deadlock) emit distinct ascending, descending, and open-fifth phrases"
  )
  func allThreeTurnOutcomePhrasesAreExercised() throws {
    let outcomes: [(RelativeWinner, [(degree: Int, octave: Int)])] = [
      (.you, BellPitchMapping.correctResultPhrase),
      (.opponent, BellPitchMapping.incorrectResultPhrase),
      (.none, BellPitchMapping.deadlockResultPhrase),
    ]
    for (desired, expectedPhrase) in outcomes {
      let audio = SilentSoundPlayer()
      let localDriver = LocalMatchDriver(seed: 1926)
      let stubOnline = StubOnlineDriver()
      let model = MatchFlowModel(
        seed: 1926,
        profileStore: InMemoryCandidateProfileStore(),
        soundPlayer: audio,
        focusGuardDuration: .zero,
        revealOpeningBeatDuration: .zero,
        driver: localDriver,
        onlineDriver: stubOnline
      )
      model.startMatch()
      var stagedTurn: (resolution: VisibleTurnResolution, board: MatchBoard)?
      outer: for p1Pick in Ideology.allCases {
        for p2Pick in Ideology.allCases {
          if let candidate = try localDriver.stageFirstTurn(
            playerPick: p1Pick, opponentPick: p2Pick),
            candidate.resolution.winner == desired
          {
            stagedTurn = candidate
            break outer
          }
        }
      }
      let staged = try #require(stagedTurn, "Expected a RuleSet v6 turn producing \(desired)")
      #expect(staged.resolution.winner == desired)

      model.startOnlineMatch()
      stubOnline.emit(.started(staged.board))
      let beforeSequences = audio.playedScaleSequences.count
      stubOnline.emit(.resolved(staged.resolution, staged.board))
      #expect(audio.playedScaleSequences.count == beforeSequences + 1)
      let emitted = try #require(audio.playedScaleSequences.last)
      #expect(emitted.map(\.degree) == expectedPhrase.map(\.degree))
      #expect(emitted.map(\.octave) == expectedPhrase.map(\.octave))
    }
  }

  @Test("Online queue music, cast tonic, reconnect sync retention, and cancel-from-result audio")
  func onlineAudioLifecycle() async throws {
    let audio = SilentSoundPlayer()
    let stubOnline = StubOnlineDriver()
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: audio,
      focusGuardDuration: .zero,
      onlineDriver: stubOnline
    )
    model.dismissTitleSplash(playSound: false)
    #expect(audio.activeMusicTrack == MusicTrack.menuTrack)

    // Entering queue switches to waiting bed; cancelling from Home returns to menu bed
    model.startOnlineMatch()
    #expect(audio.activeMusicTrack == MusicTrack.queueTrack)
    model.cancelOnlineQueue()
    #expect(audio.activeMusicTrack == MusicTrack.menuTrack)

    // Match start draws a debate track; online cast (not immediately resolved) plays octave-4 tonic
    model.startOnlineMatch()
    var rng = SeededRandomNumberGenerator(seed: 1926)
    let state = MatchState.start(
      p1Bases: .defaultSurrealProfile,
      p2Bases: .uniform(.conservative),
      rules: .v6Online,
      using: &rng
    )
    let board = MatchBoard(
      visibleState: state.visibleState(for: .playerOne),
      rules: .v6Online,
      opponentLook: .vultureSenator,
      opponentName: "Rival",
      isOnline: true,
      stage: model.activeMatchStage
    )
    stubOnline.emit(.started(board))
    let startedTrack = try #require(model.activeDebateTrack)
    #expect(audio.activeMusicTrack == startedTrack)
    #expect(audio.musicRequests.last?.forceRestart == true)

    let degreesBeforeCast = audio.playedScaleDegrees.count
    model.castBallot(model.availableOptions[0])
    #expect(audio.playedScaleDegrees.count == degreesBeforeCast + 1)
    #expect(audio.playedScaleDegrees.last?.degree == 1)
    #expect(audio.playedScaleDegrees.last?.octave == 4)

    // Reconnect `.synced` keeps the same debate track without force-restarting
    stubOnline.emit(.synced(board))
    #expect(model.activeDebateTrack == startedTrack)
    #expect(audio.musicRequests.last?.track == startedTrack)
    #expect(audio.musicRequests.last?.forceRestart == false)

    // Match finish plays gameOverTrack; tapping Play Again then cancelling queue restores gameOverTrack (not menu!)
    stubOnline.emit(
      .finished(
        MatchEnding(
          outcome: .youWon,
          endReason: .completed,
          yourTotalHalfPoints: 120,
          opponentTotalHalfPoints: 80
        )
      )
    )
    #expect(model.screen == .result)
    #expect(audio.activeMusicTrack == MusicTrack.gameOverTrack)

    model.playAgain()
    #expect(audio.activeMusicTrack == MusicTrack.queueTrack)
    model.cancelOnlineQueue()
    #expect(model.screen == .result)
    #expect(audio.activeMusicTrack == MusicTrack.gameOverTrack)
    #expect(audio.musicRequests.last?.forceRestart == false)
  }

  @Test(
    "Quiz answer taps emit pitched selection bells and debug stage bypasses splash except title-splash"
  )
  func quizSelectionBellsAndDebugSplashGating() {
    let audio = SilentSoundPlayer()
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: audio,
      launchConfiguration: MatchLaunchConfiguration(initialSeed: 1926, initialStage: "home")
    )
    #expect(model.isShowingTitleSplash == false)
    model.activateLobbyMusicIfNeeded()
    #expect(audio.activeMusicTrack == MusicTrack.menuTrack)

    model.openAlignmentQuiz()
    model.selectQuizAnswer(.reactionary)
    #expect(
      audio.playedScaleDegrees.last?.degree == BellPitchMapping.selectionDegree(for: .reactionary))

    let splashModel = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      launchConfiguration: MatchLaunchConfiguration(initialSeed: 1926, initialStage: "title-splash")
    )
    #expect(splashModel.isShowingTitleSplash == true)
    #expect(splashModel.titleSplashAutoDismissDuration == nil)
  }
}

@MainActor
private final class StubOnlineDriver: MatchDriving {
  private var onUpdate: (@MainActor (MatchUpdate) -> Void)?

  func attach(_ onUpdate: @escaping @MainActor (MatchUpdate) -> Void) {
    self.onUpdate = onUpdate
  }

  func begin(_ request: MatchRequest) {}
  func submit(turnIndex: Int, ideology: Ideology) {}
  func leave() {}

  func emit(_ update: MatchUpdate) {
    onUpdate?(update)
  }
}
