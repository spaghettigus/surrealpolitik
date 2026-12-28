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
}

/// Single-owner audio playback boundary so mute state stays centralized.
public protocol SoundPlaying: AnyObject {
  var isMuted: Bool { get set }
  func play(_ cue: SoundCue)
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

  private static func synthesizeBuffer(
    for cue: SoundCue,
    format: AVAudioFormat
  ) -> AVAudioPCMBuffer? {
    let sampleRate = format.sampleRate
    let duration: Double =
      switch cue {
      case .wheelClick: 0.045
      case .buttonTick: 0.035
      case .ballotStamp: 0.11
      case .paperRustle: 0.14
      case .defeatThud: 0.22
      case .deadlockBell: 0.30
      case .victoryFanfare: 0.36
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
      case .wheelClick:
        sample = sin(2.0 * .pi * 920.0 * t) * 0.24 * exp(-progress * 11.0)
      case .buttonTick:
        sample = sin(2.0 * .pi * 680.0 * t) * 0.18 * exp(-progress * 12.0)
      case .ballotStamp:
        let thump = sin(2.0 * .pi * (145.0 - 70.0 * progress) * t) * 0.42
        let click = nextNoise() * 0.14 * exp(-progress * 14.0)
        sample = (thump + click) * exp(-progress * 7.5)
      case .paperRustle:
        sample = nextNoise() * 0.11 * sin(.pi * progress) * exp(-progress * 2.5)
      case .defeatThud:
        let drop = sin(2.0 * .pi * (170.0 - 95.0 * progress) * t)
        sample = drop * 0.34 * exp(-progress * 4.2)
      case .deadlockBell:
        let ring = sin(2.0 * .pi * 587.33 * t) + 0.45 * sin(2.0 * .pi * 1174.66 * t)
        sample = ring * 0.18 * exp(-progress * 4.5)
      case .victoryFanfare:
        let freq: Double =
          progress < 0.33 ? 440.0 : (progress < 0.66 ? 554.37 : 659.25)
        sample = sin(2.0 * .pi * freq * t) * 0.24 * exp(-progress * 2.5)
      }

      channel[i] = Float(max(-0.9, min(0.9, sample)))
    }
    return buffer
  }
}

/// Test and preview audio player that records unmuted cues without hardware output.
public final class SilentSoundPlayer: SoundPlaying {
  public var isMuted: Bool
  public private(set) var playedCues: [SoundCue] = []

  public init(isMuted: Bool = false) {
    self.isMuted = isMuted
  }

  public func play(_ cue: SoundCue) {
    guard !isMuted else { return }
    playedCues.append(cue)
  }
}
