import Foundation
import Testing

@testable import GameUI

@Suite("AudioCatalog, AudioController, and Bundled Audio Assets")
struct AudioControllerTests {
  @Test("Every MusicTrack resolves a non-nil .m4a URL in Bundle.module")
  func allMusicTracksResolveInBundle() {
    for track in MusicTrack.allCases {
      let url = AudioBundleResolver.url(for: track)
      #expect(url != nil, "Missing bundled music track: \(track.resourceName).m4a")
    }
  }

  @Test("Every SoundCue primary and variant .m4a resource resolves in Bundle.module")
  func allSoundCuesResolveInBundle() {
    for cue in SoundCue.allCases {
      #expect(!cue.assetResourceNames.isEmpty)
      for resourceName in cue.assetResourceNames {
        let url = AudioBundleResolver.sfxURL(named: resourceName)
        #expect(
          url != nil, "Missing bundled SFX asset: \(resourceName).m4a for cue \(cue.rawValue)")
      }
    }
  }

  @Test("All 11 BellTone .m4a resources resolve in Bundle.module")
  func allBellTonesResolveInBundle() {
    #expect(BellTone.allCases.count == 11)
    for bell in BellTone.allCases {
      let url = AudioBundleResolver.url(for: bell)
      #expect(url != nil, "Missing bundled bell tone: \(bell.resourceName).m4a")
    }
  }

  @Test("All bundled SFX and bell .m4a files decode cleanly to canonical stereo 44.1kHz PCM")
  func allSfxAndBellsDecodeToCanonicalPCM() throws {
    let uniqueSfxNames = Set(SoundCue.allCases.flatMap(\.assetResourceNames))
    for name in uniqueSfxNames {
      let url = try #require(AudioBundleResolver.sfxURL(named: name))
      let buffer = try #require(
        AudioController.loadCanonicalPCMBuffer(from: url),
        "Failed to decode SFX to canonical PCM: \(name).m4a"
      )
      #expect(buffer.frameLength > 0)
      #expect(buffer.format.channelCount == AudioController.canonicalChannelCount)
      #expect(buffer.format.sampleRate == AudioController.canonicalSampleRate)
    }

    for bell in BellTone.allCases {
      let url = try #require(AudioBundleResolver.url(for: bell))
      let buffer = try #require(
        AudioController.loadCanonicalPCMBuffer(from: url),
        "Failed to decode bell to canonical PCM: \(bell.resourceName).m4a"
      )
      #expect(buffer.frameLength > 0)
      #expect(buffer.format.channelCount == AudioController.canonicalChannelCount)
      #expect(buffer.format.sampleRate == AudioController.canonicalSampleRate)
    }
  }

  @Test("MusicalKey midiNote computes exact root and scale degrees")
  func musicalKeyMidiNotes() {
    #expect(MusicalKey.cMajor.midiNote(degree: 1, octave: 3) == 48)
    #expect(MusicalKey.cMajor.midiNote(degree: 1, octave: 4) == 60)
    #expect(MusicalKey.cMajor.midiNote(degree: 5, octave: 3) == 55)
    #expect(MusicalKey.bDorian.midiNote(degree: 1, octave: 3) == 47)
    #expect(MusicalKey.bDorian.midiNote(degree: 3, octave: 3) == 50)
    #expect(MusicalKey.bFlatMinor.midiNote(degree: 1, octave: 3) == 46)
    #expect(MusicalKey.bFlatMinor.midiNote(degree: 6, octave: 3) == 54)
  }

  @Test("BellPitchMapping resolves nearest recorded bell and exact varispeed rate")
  func bellPitchMappingResolution() {
    let cMajorRoot = BellPitchMapping.resolve(degree: 1, octave: 3, key: .cMajor)
    #expect(cMajorRoot.bell == .c3)
    #expect(cMajorRoot.targetMidiNote == 48)
    #expect(cMajorRoot.semitoneShift == 0)
    #expect(abs(cMajorRoot.playbackRate - 1.0) < 0.0001)

    let bDorianRoot = BellPitchMapping.resolve(degree: 1, octave: 3, key: .bDorian)
    #expect(bDorianRoot.bell == .c3)
    #expect(bDorianRoot.targetMidiNote == 47)
    #expect(bDorianRoot.semitoneShift == -1)
    #expect(abs(bDorianRoot.playbackRate - pow(2.0, -1.0 / 12.0)) < 0.0001)

    let bFlatMinorSixth = BellPitchMapping.resolve(degree: 6, octave: 3, key: .bFlatMinor)
    #expect(bFlatMinorSixth.bell == .f3)
    #expect(bFlatMinorSixth.targetMidiNote == 54)
    #expect(bFlatMinorSixth.semitoneShift == 1)
    #expect(abs(bFlatMinorSixth.playbackRate - pow(2.0, 1.0 / 12.0)) < 0.0001)
  }

  @Test("MusicTrack metadata encodes loop points, keys, and stinger timing")
  func musicTrackMetadata() {
    #expect(MusicTrack.allCases.count == 9)
    #expect(MusicTrack.mastheadCelebration.loopStartSeconds == 12.800)
    #expect(MusicTrack.mastheadCelebration.key == .cMajor)
    #expect(MusicTrack.debateFloorBattle.loopStartSeconds == 11.294118)
    #expect(MusicTrack.debateFloorBattle.key == .bDorian)
    #expect(MusicTrack.midnightFilibuster.key == .bFlatMinor)
    #expect(MusicTrack.campaignStinger.isStinger)
    #expect(MusicTrack.campaignStinger.stingerDurationSeconds == 10.4)
    #expect(MusicTrack.campaignStinger.riserLeadSeconds == 0.800)
  }

  @Test("AudioController persists separate music and SFX mute flags without touching hardware")
  func audioControllerMutePersistence() throws {
    let suiteName = "surrealpolitik.tests.audio.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let controller = AudioController(defaults: defaults)
    #expect(!controller.isMusicMuted)
    #expect(!controller.isSfxMuted)
    #expect(!controller.isMuted)
    #expect(controller.activeKey == .cMajor)

    controller.isMusicMuted = true
    #expect(controller.isMusicMuted)
    #expect(!controller.isSfxMuted)
    #expect(!controller.isMuted)

    controller.isSfxMuted = true
    #expect(controller.isMuted)

    let reloaded = AudioController(defaults: defaults)
    #expect(reloaded.isMusicMuted)
    #expect(reloaded.isSfxMuted)
    #expect(reloaded.isMuted)

    reloaded.isMuted = false
    #expect(!reloaded.isMusicMuted)
    #expect(!reloaded.isSfxMuted)
  }

  @Test("SilentSoundPlayer records cues, scale degrees, music tracks, and stingers")
  func silentSoundPlayerRecordsAllSignals() {
    let player = SilentSoundPlayer()
    player.play(.gavelStrike)
    player.setMusic(.debateFloorBattle)
    player.playScaleDegree(3, octave: 4)
    player.playStinger(.campaignStinger)

    #expect(player.playedCues == [.gavelStrike])
    #expect(player.activeMusicTrack == .debateFloorBattle)
    #expect(player.activeKey == .bDorian)
    #expect(player.requestedMusicTracks == [.debateFloorBattle])
    #expect(player.playedScaleDegrees.count == 1)
    #expect(player.playedScaleDegrees[0].degree == 3)
    #expect(player.playedScaleDegrees[0].octave == 4)
    #expect(player.playedStingers == [.campaignStinger])

    player.isMuted = true
    player.play(.buttonTick)
    player.playScaleDegree(1)
    player.playStinger(.campaignStinger)

    #expect(player.playedCues == [.gavelStrike])
    #expect(player.playedScaleDegrees.count == 1)
    #expect(player.playedStingers.count == 1)
  }

  @Test(
    "AudioController tracks interruptions and media-services resets safely without touching hardware when muted"
  )
  func audioControllerInterruptionAndResetLifecycle() throws {
    let suiteName = "surrealpolitik.tests.audio.lifecycle.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let controller = AudioController(defaults: defaults)
    controller.isMuted = true
    controller.setMusic(.debateFloorBattle)
    #expect(controller.activeMusicTrack == .debateFloorBattle)
    #expect(controller.activeKey == .bDorian)
    #expect(!controller.isInterrupted)

    // Interruption begins: marks interrupted and keeps active track metadata intact
    controller.handleAudioInterruption(began: true, shouldResume: false)
    #expect(controller.isInterrupted)
    #expect(controller.activeMusicTrack == .debateFloorBattle)

    // Foreground while interrupted must not clear interruption flag prematurely
    controller.handleAppForeground()
    #expect(controller.isInterrupted)

    // Interruption ends with shouldResume: clears interruption cleanly
    controller.handleAudioInterruption(began: false, shouldResume: true)
    #expect(!controller.isInterrupted)
    #expect(controller.activeMusicTrack == .debateFloorBattle)

    // Media services reset preserves track & key state without crashing
    controller.handleAudioInterruption(began: true, shouldResume: false)
    controller.handleMediaServicesReset()
    #expect(!controller.isInterrupted)
    #expect(controller.activeMusicTrack == .debateFloorBattle)
    #expect(controller.activeKey == .bDorian)
  }
}
