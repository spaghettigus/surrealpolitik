import AVFoundation
import Foundation

/// Discrete 1920s mechanical & theatrical sound cues owned by Swift (zero audio inside `.riv`).
public nonisolated enum SoundCue: String, CaseIterable, Sendable {
  case wheelClick
  case ballotStamp
  case paperRustle
  case victoryFanfare
  case defeatThud
  case deadlockBell
  case buttonTick
  case gavelStrike
  case crowdGasp
  case crowdApplause
  case crowdCough
  case debateTimerTick
  case debateTimerBell
  case curtainWhoosh
  case sheetOpen
  case sheetClose
  case confirmChime
  case cancelChime
  case errorNotice

  /// Optional custom Foley asset name (`foley_<rawValue>.m4a`) checked before the mastered library.
  public var foleyOverrideResourceName: String {
    "foley_\(rawValue)"
  }

  /// Mastered `.m4a` asset names in `Resources/Audio/SFX/`.
  public var assetResourceNames: [String] {
    switch self {
    case .wheelClick:
      ["wheel_clack_1", "wheel_clack_2", "wheel_clack_3", "wheel_clack_4"]
    case .ballotStamp:
      ["ballot_tumble"]
    case .paperRustle:
      ["paper_flip"]
    case .victoryFanfare, .crowdApplause:
      ["ovation_1", "ovation_2", "ovation_3"]
    case .defeatThud:
      ["defeat_cadence"]
    case .deadlockBell:
      ["deadlock_warble"]
    case .buttonTick:
      ["button_pop"]
    case .gavelStrike:
      ["gavel_strike"]
    case .crowdGasp:
      ["tension_swell"]
    case .crowdCough:
      ["heckle_drop"]
    case .debateTimerTick:
      ["brass_snap"]
    case .debateTimerBell:
      ["rally_rise"]
    case .curtainWhoosh:
      ["curtain_rise"]
    case .sheetOpen:
      ["sheet_open"]
    case .sheetClose:
      ["sheet_close"]
    case .confirmChime:
      ["confirm_chime"]
    case .cancelChime:
      ["cancel_chime"]
    case .errorNotice:
      ["notice_buzz"]
    }
  }

  public var primaryResourceName: String {
    assetResourceNames[0]
  }

  public var selectionMode: SoundCueSelectionMode {
    switch self {
    case .wheelClick: .roundRobin
    case .victoryFanfare, .crowdApplause: .random
    default: .single
    }
  }

  /// Whether rapid repeated triggers within 120ms should be coalesced.
  public var deduplicatesRapidRetriggers: Bool {
    switch self {
    case .buttonTick, .paperRustle, .sheetOpen, .sheetClose, .confirmChime, .cancelChime,
      .errorNotice:
      true
    default:
      false
    }
  }
}

/// Single-owner audio playback boundary so mute state stays centralized.
public protocol SoundPlaying: AnyObject {
  var isMuted: Bool { get set }
  func play(_ cue: SoundCue)
}

/// Expanded audio controller boundary supporting independent music/SFX mute, scale bells, and music streaming.
public protocol AudioControlling: SoundPlaying {
  var isMusicMuted: Bool { get set }
  var isSfxMuted: Bool { get set }
  var activeMusicTrack: MusicTrack? { get }
  var activeKey: MusicalKey { get }

  func playScaleDegree(_ degree: Int, octave: Int)
  func playScaleSequence(_ notes: [(degree: Int, octave: Int)], stepDuration: Duration)
  func setMusic(_ track: MusicTrack?)
  func setMusic(_ track: MusicTrack?, forceRestart: Bool)
  func playStinger(_ track: MusicTrack)
  func handleAppBackground()
  func handleAppForeground()
}

extension AudioControlling {
  public func playScaleDegree(_ degree: Int) {
    playScaleDegree(degree, octave: 3)
  }

  public func playScaleSequence(
    _ notes: [(degree: Int, octave: Int)],
    stepDuration: Duration = .milliseconds(85)
  ) {
    for note in notes {
      playScaleDegree(note.degree, octave: note.octave)
    }
  }

  public func setMusic(_ track: MusicTrack?, forceRestart: Bool) {
    setMusic(track)
  }

  public func playStinger() {
    playStinger(.campaignStinger)
  }
}

/// Synthesizes crisp 1920s percussive & mechanical PCM buffers via `AVAudioEngine`.
/// Engine startup is deferred until the first unmuted `play(_:)` call so tests never touch hardware.
public final class ProceduralSoundPlayer: SoundPlaying {
  private static let muteDefaultsKey = "surrealpolitik.audio.isMuted"

  public var isMuted: Bool {
    didSet {
      defaults.set(isMuted, forKey: Self.muteDefaultsKey)
    }
  }

  private let defaults: UserDefaults
  private var engine: AVAudioEngine?
  private var playerNode: AVAudioPlayerNode?
  private var format: AVAudioFormat?
  private var buffers: [SoundCue: AVAudioPCMBuffer] = [:]

  public init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    self.isMuted = defaults.bool(forKey: Self.muteDefaultsKey)
  }

  public func play(_ cue: SoundCue) {
    guard !isMuted else { return }
    guard ensureEngineReady(), let playerNode, let buffer = buffers[cue] else { return }
    playerNode.scheduleBuffer(buffer, at: nil, options: .interrupts)
    if !playerNode.isPlaying {
      playerNode.play()
    }
  }

  private func ensureEngineReady() -> Bool {
    if let engine, engine.isRunning {
      return true
    }
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.ambient, options: [.mixWithOthers])
      try session.setActive(true)

      let audioEngine = engine ?? AVAudioEngine()
      let node = playerNode ?? AVAudioPlayerNode()
      let sampleRate = 44_100.0
      guard let audioFormat = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)
      else { return false }

      if engine == nil {
        audioEngine.attach(node)
        audioEngine.connect(node, to: audioEngine.mainMixerNode, format: audioFormat)
      }
      if buffers.isEmpty {
        for cue in SoundCue.allCases {
          if let buffer = Self.synthesizeBuffer(for: cue, format: audioFormat) {
            buffers[cue] = buffer
          }
        }
      }
      try audioEngine.start()
      engine = audioEngine
      playerNode = node
      format = audioFormat
      return true
    } catch {
      return false
    }
  }

  static func synthesizeBuffer(
    for cue: SoundCue,
    format: AVAudioFormat
  ) -> AVAudioPCMBuffer? {
    let sampleRate = format.sampleRate
    let duration: Double =
      switch cue {
      case .wheelClick, .debateTimerTick: 0.045
      case .buttonTick, .sheetOpen, .sheetClose: 0.035
      case .ballotStamp, .gavelStrike: 0.11
      case .paperRustle, .curtainWhoosh, .crowdCough: 0.14
      case .defeatThud, .errorNotice: 0.22
      case .deadlockBell, .debateTimerBell, .confirmChime, .cancelChime, .crowdGasp: 0.30
      case .victoryFanfare, .crowdApplause: 0.36
      }

    let frameCount = AVAudioFrameCount(sampleRate * duration)
    guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
      return nil
    }
    buffer.frameLength = frameCount
    guard let channel = buffer.floatChannelData?[0] else { return nil }

    var rngState: UInt64 = 0x1924_C0DE
    func nextNoise() -> Double {
      rngState = rngState &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      let unit = Double((rngState >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF)
      return unit * 2.0 - 1.0
    }

    for i in 0..<Int(frameCount) {
      let t = Double(i) / sampleRate
      let progress = t / duration
      let sample: Double

      switch cue {
      case .wheelClick, .debateTimerTick:
        sample = sin(2.0 * .pi * 920.0 * t) * 0.24 * exp(-progress * 11.0)
      case .buttonTick, .sheetOpen, .sheetClose:
        sample = sin(2.0 * .pi * 680.0 * t) * 0.18 * exp(-progress * 12.0)
      case .ballotStamp, .gavelStrike:
        let thump = sin(2.0 * .pi * (145.0 - 70.0 * progress) * t) * 0.42
        let click = nextNoise() * 0.14 * exp(-progress * 14.0)
        sample = (thump + click) * exp(-progress * 7.5)
      case .paperRustle, .curtainWhoosh, .crowdCough:
        sample = nextNoise() * 0.11 * sin(.pi * progress) * exp(-progress * 2.5)
      case .defeatThud, .errorNotice:
        let drop = sin(2.0 * .pi * (170.0 - 95.0 * progress) * t)
        sample = drop * 0.34 * exp(-progress * 4.2)
      case .deadlockBell, .debateTimerBell, .confirmChime, .cancelChime, .crowdGasp:
        let ring = sin(2.0 * .pi * 587.33 * t) + 0.45 * sin(2.0 * .pi * 1174.66 * t)
        sample = ring * 0.18 * exp(-progress * 4.5)
      case .victoryFanfare, .crowdApplause:
        let freq: Double =
          progress < 0.33 ? 440.0 : (progress < 0.66 ? 554.37 : 659.25)
        sample = sin(2.0 * .pi * freq * t) * 0.24 * exp(-progress * 2.5)
      }

      channel[i] = Float(max(-0.9, min(0.9, sample)))
    }
    return buffer
  }
}

/// Test and preview audio player that records unmuted cues, bells, music, and stingers without hardware output.
public final class SilentSoundPlayer: AudioControlling {
  public var isMusicMuted: Bool
  public var isSfxMuted: Bool

  public var isMuted: Bool {
    get { isMusicMuted && isSfxMuted }
    set {
      isMusicMuted = newValue
      isSfxMuted = newValue
    }
  }

  public private(set) var activeMusicTrack: MusicTrack?
  public private(set) var activeKey: MusicalKey = .cMajor
  public private(set) var playedCues: [SoundCue] = []
  public private(set) var playedScaleDegrees: [(degree: Int, octave: Int)] = []
  public private(set) var playedScaleSequences: [[(degree: Int, octave: Int)]] = []
  public private(set) var requestedMusicTracks: [MusicTrack?] = []
  public private(set) var musicRequests: [(track: MusicTrack?, forceRestart: Bool)] = []
  public private(set) var playedStingers: [MusicTrack] = []

  public init(isMuted: Bool = false) {
    self.isMusicMuted = isMuted
    self.isSfxMuted = isMuted
  }

  public func play(_ cue: SoundCue) {
    guard !isSfxMuted else { return }
    playedCues.append(cue)
  }

  public func playScaleDegree(_ degree: Int, octave: Int = 3) {
    guard !isSfxMuted else { return }
    playedScaleDegrees.append((degree: degree, octave: octave))
  }

  public func playScaleSequence(
    _ notes: [(degree: Int, octave: Int)],
    stepDuration: Duration = .milliseconds(85)
  ) {
    guard !isSfxMuted, !notes.isEmpty else { return }
    playedScaleSequences.append(notes)
    for note in notes {
      playedScaleDegrees.append(note)
    }
  }

  public func setMusic(_ track: MusicTrack?) {
    setMusic(track, forceRestart: false)
  }

  public func setMusic(_ track: MusicTrack?, forceRestart: Bool) {
    activeMusicTrack = track
    activeKey = track?.key ?? .cMajor
    requestedMusicTracks.append(track)
    musicRequests.append((track: track, forceRestart: forceRestart))
  }

  public func playStinger(_ track: MusicTrack = .campaignStinger) {
    guard !isMusicMuted else { return }
    playedStingers.append(track)
  }

  public func handleAppBackground() {}
  public func handleAppForeground() {}
}
