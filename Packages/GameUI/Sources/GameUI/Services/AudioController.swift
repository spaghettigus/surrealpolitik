import AVFoundation
import Foundation

/// Single-owner native iOS audio controller.
///
/// - Preloads short SFX and bell samples as PCM buffers on `AVAudioEngine` (with `AVAudioUnitVarispeed`
///   for key-matched bell pitches).
/// - Disk-streams music and stingers via `AVAudioPlayer` (at most 1 music player resident) so RAM
///   stays around 1-2 MB.
/// - Defers `AVAudioSession` and `AVAudioEngine` setup until the first unmuted playback call so unit
///   tests never touch hardware.
@MainActor
public final class AudioController: AudioControlling {
  private static let musicMuteDefaultsKey = "surrealpolitik.audio.isMusicMuted"
  private static let sfxMuteDefaultsKey = "surrealpolitik.audio.isSfxMuted"
  private static let deduplicationWindowSeconds: TimeInterval = 0.120
  private static let fadeOutDurationSeconds: TimeInterval = 0.35
  private static let fadeInDurationSeconds: TimeInterval = 0.80
  private static let duckedMusicVolume: Float = 0.20

  public var isMusicMuted: Bool {
    didSet {
      defaults.set(isMusicMuted, forKey: Self.musicMuteDefaultsKey)
      handleMusicMuteChanged()
    }
  }

  public var isSfxMuted: Bool {
    didSet {
      defaults.set(isSfxMuted, forKey: Self.sfxMuteDefaultsKey)
    }
  }

  public var isMuted: Bool {
    get { isMusicMuted && isSfxMuted }
    set {
      isMusicMuted = newValue
      isSfxMuted = newValue
    }
  }

  public private(set) var activeMusicTrack: MusicTrack?
  public private(set) var activeKey: MusicalKey = .cMajor

  private let defaults: UserDefaults
  private var engine: AVAudioEngine?
  private var sfxNode: AVAudioPlayerNode?
  private var bellNode: AVAudioPlayerNode?
  private var bellVarispeed: AVAudioUnitVarispeed?
  private var sfxBuffers: [String: AVAudioPCMBuffer] = [:]
  private var bellBuffers: [BellTone: AVAudioPCMBuffer] = [:]
  private var roundRobinIndices: [SoundCue: Int] = [:]
  private var lastPlayedAt: [SoundCue: TimeInterval] = [:]

  private var musicPlayer: AVAudioPlayer?
  private var musicLoopDelegate: AudioPlayerCompletionDelegate?
  private var stingerPlayer: AVAudioPlayer?
  private var stingerDelegate: AudioPlayerCompletionDelegate?
  private var fadeCleanupTask: Task<Void, Never>?
  private var isAudioSessionConfigured = false

  public init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    self.isMusicMuted = defaults.bool(forKey: Self.musicMuteDefaultsKey)
    self.isSfxMuted = defaults.bool(forKey: Self.sfxMuteDefaultsKey)
  }

  public func play(_ cue: SoundCue) {
    guard !isSfxMuted else { return }
    let now = ProcessInfo.processInfo.systemUptime
    if cue.deduplicatesRapidRetriggers,
      let last = lastPlayedAt[cue],
      now - last < Self.deduplicationWindowSeconds
    {
      return
    }
    lastPlayedAt[cue] = now

    guard ensureEngineReady(), let sfxNode else { return }
    guard let buffer = resolveSfxBuffer(for: cue) else { return }
    sfxNode.scheduleBuffer(buffer, at: nil, options: [])
    if !sfxNode.isPlaying {
      sfxNode.play()
    }
  }

  public func playScaleDegree(_ degree: Int, octave: Int = 3) {
    guard !isSfxMuted else { return }
    guard ensureEngineReady(), let bellNode, let bellVarispeed else { return }

    let resolution = BellPitchMapping.resolve(degree: degree, octave: octave, key: activeKey)
    guard let buffer = resolveBellBuffer(for: resolution.bell) else { return }

    bellVarispeed.rate = Float(resolution.playbackRate)
    bellNode.scheduleBuffer(buffer, at: nil, options: .interrupts)
    if !bellNode.isPlaying {
      bellNode.play()
    }
  }

  public func setMusic(_ track: MusicTrack?) {
    activeMusicTrack = track
    activeKey = track?.key ?? .cMajor

    fadeCleanupTask?.cancel()
    fadeCleanupTask = nil

    guard let track, !isMusicMuted else {
      fadeOutAndReleaseMusicPlayer()
      return
    }

    guard ensureAudioSessionConfigured() else { return }
    guard let url = AudioBundleResolver.url(for: track) else { return }

    let previousPlayer = musicPlayer
    previousPlayer?.setVolume(0, fadeDuration: Self.fadeOutDurationSeconds)

    do {
      let nextPlayer = try AVAudioPlayer(contentsOf: url)
      nextPlayer.volume = 0
      if track.loopStartSeconds > 0 {
        nextPlayer.numberOfLoops = 0
        let loopStart = track.loopStartSeconds
        let delegate = AudioPlayerCompletionDelegate { [weak self, weak nextPlayer] in
          guard let self, let player = nextPlayer, self.musicPlayer === player else { return }
          guard !self.isMusicMuted else { return }
          player.currentTime = loopStart
          player.play()
        }
        nextPlayer.delegate = delegate
        musicLoopDelegate = delegate
      } else {
        nextPlayer.numberOfLoops = -1
        musicLoopDelegate = nil
      }

      nextPlayer.prepareToPlay()
      nextPlayer.play()
      nextPlayer.setVolume(
        stingerPlayer?.isPlaying == true ? Self.duckedMusicVolume : 1.0,
        fadeDuration: Self.fadeInDurationSeconds)
      musicPlayer = nextPlayer

      if let previousPlayer {
        fadeCleanupTask = Task { [weak self] in
          try? await Task.sleep(for: .milliseconds(360))
          guard !Task.isCancelled else { return }
          if self?.musicPlayer !== previousPlayer {
            previousPlayer.stop()
          }
        }
      }
    } catch {
      return
    }
  }

  public func playStinger(_ track: MusicTrack = .campaignStinger) {
    guard !isMusicMuted else { return }
    guard ensureAudioSessionConfigured() else { return }
    guard let url = AudioBundleResolver.url(for: track) else { return }

    stingerPlayer?.stop()
    stingerPlayer = nil
    stingerDelegate = nil

    musicPlayer?.setVolume(Self.duckedMusicVolume, fadeDuration: Self.fadeOutDurationSeconds)

    do {
      let player = try AVAudioPlayer(contentsOf: url)
      player.numberOfLoops = 0
      let delegate = AudioPlayerCompletionDelegate { [weak self, weak player] in
        guard let self else { return }
        if self.stingerPlayer === player {
          self.stingerPlayer = nil
          self.stingerDelegate = nil
        }
        if !self.isMusicMuted {
          self.musicPlayer?.setVolume(1.0, fadeDuration: Self.fadeOutDurationSeconds)
        }
      }
      player.delegate = delegate
      player.prepareToPlay()
      player.play()
      stingerPlayer = player
      stingerDelegate = delegate
    } catch {
      musicPlayer?.setVolume(1.0, fadeDuration: Self.fadeOutDurationSeconds)
    }
  }

  public func handleAppBackground() {
    musicPlayer?.pause()
    stingerPlayer?.pause()
    engine?.pause()
  }

  public func handleAppForeground() {
    guard !isMusicMuted || !isSfxMuted else { return }
    if let engine, !engine.isRunning {
      try? engine.start()
    }
    if !isMusicMuted {
      if let musicPlayer, !musicPlayer.isPlaying {
        musicPlayer.play()
      } else if musicPlayer == nil, let activeMusicTrack {
        setMusic(activeMusicTrack)
      }
      if let stingerPlayer, !stingerPlayer.isPlaying {
        stingerPlayer.play()
      }
    }
  }

  private func handleMusicMuteChanged() {
    if isMusicMuted {
      fadeOutAndReleaseMusicPlayer()
      stingerPlayer?.stop()
      stingerPlayer = nil
      stingerDelegate = nil
    } else if let activeMusicTrack {
      setMusic(activeMusicTrack)
    }
  }

  private func fadeOutAndReleaseMusicPlayer() {
    fadeCleanupTask?.cancel()
    guard let existing = musicPlayer else { return }
    musicPlayer = nil
    musicLoopDelegate = nil
    existing.setVolume(0, fadeDuration: Self.fadeOutDurationSeconds)
    fadeCleanupTask = Task {
      try? await Task.sleep(for: .milliseconds(360))
      guard !Task.isCancelled else { return }
      existing.stop()
    }
  }

  private func ensureAudioSessionConfigured() -> Bool {
    if isAudioSessionConfigured {
      return true
    }
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.ambient, options: [.mixWithOthers])
      try session.setActive(true)
      isAudioSessionConfigured = true
      return true
    } catch {
      return false
    }
  }

  private func ensureEngineReady() -> Bool {
    if let engine, engine.isRunning {
      return true
    }
    guard ensureAudioSessionConfigured() else { return false }

    do {
      let audioEngine = engine ?? AVAudioEngine()
      let sfx = sfxNode ?? AVAudioPlayerNode()
      let bell = bellNode ?? AVAudioPlayerNode()
      let varispeed = bellVarispeed ?? AVAudioUnitVarispeed()

      if engine == nil {
        audioEngine.attach(sfx)
        audioEngine.attach(bell)
        audioEngine.attach(varispeed)
        audioEngine.connect(sfx, to: audioEngine.mainMixerNode, format: nil)
        audioEngine.connect(bell, to: varispeed, format: nil)
        audioEngine.connect(varispeed, to: audioEngine.mainMixerNode, format: nil)
      }

      try audioEngine.start()
      engine = audioEngine
      sfxNode = sfx
      bellNode = bell
      bellVarispeed = varispeed
      return true
    } catch {
      return false
    }
  }

  private func resolveSfxBuffer(for cue: SoundCue) -> AVAudioPCMBuffer? {
    if let foleyURL = AudioBundleResolver.foleyOverrideURL(for: cue) {
      let key = cue.foleyOverrideResourceName
      if let cached = sfxBuffers[key] {
        return cached
      }
      if let loaded = loadPCMBuffer(from: foleyURL) {
        sfxBuffers[key] = loaded
        return loaded
      }
    }

    let resourceName = selectResourceName(for: cue)
    if let cached = sfxBuffers[resourceName] {
      return cached
    }
    if let url = AudioBundleResolver.sfxURL(named: resourceName),
      let loaded = loadPCMBuffer(from: url)
    {
      sfxBuffers[resourceName] = loaded
      return loaded
    }

    if let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1),
      let fallback = ProceduralSoundPlayer.synthesizeBuffer(for: cue, format: format)
    {
      sfxBuffers[resourceName] = fallback
      return fallback
    }
    return nil
  }

  private func resolveBellBuffer(for bell: BellTone) -> AVAudioPCMBuffer? {
    if let cached = bellBuffers[bell] {
      return cached
    }
    guard let url = AudioBundleResolver.url(for: bell),
      let loaded = loadPCMBuffer(from: url)
    else { return nil }
    bellBuffers[bell] = loaded
    return loaded
  }

  private func selectResourceName(for cue: SoundCue) -> String {
    let candidates = cue.assetResourceNames
    guard candidates.count > 1 else { return candidates[0] }
    switch cue.selectionMode {
    case .single:
      return candidates[0]
    case .roundRobin:
      let index = roundRobinIndices[cue, default: 0]
      roundRobinIndices[cue] = (index + 1) % candidates.count
      return candidates[index]
    case .random:
      return candidates.randomElement() ?? candidates[0]
    }
  }

  private func loadPCMBuffer(from url: URL) -> AVAudioPCMBuffer? {
    do {
      let file = try AVAudioFile(forReading: url)
      let frameCount = AVAudioFrameCount(file.length)
      guard frameCount > 0,
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frameCount)
      else { return nil }
      try file.read(into: buffer)
      return buffer
    } catch {
      return nil
    }
  }
}

/// Bridges `AVAudioPlayerDelegate` completion callbacks onto `@MainActor`.
private final class AudioPlayerCompletionDelegate: NSObject, AVAudioPlayerDelegate, Sendable {
  private let onFinish: @MainActor @Sendable () -> Void

  init(onFinish: @escaping @MainActor @Sendable () -> Void) {
    self.onFinish = onFinish
    super.init()
  }

  nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    Task { @MainActor in
      onFinish()
    }
  }
}
