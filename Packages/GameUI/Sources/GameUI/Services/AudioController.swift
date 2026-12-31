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
  private static let sfxVoicePoolCount = 4
  static let canonicalSampleRate: Double = 44_100
  static let canonicalChannelCount: AVAudioChannelCount = 2

  public var isMusicMuted: Bool {
    didSet {
      defaults.set(isMusicMuted, forKey: Self.musicMuteDefaultsKey)
      handleMusicMuteChanged()
    }
  }

  public var isSfxMuted: Bool {
    didSet {
      defaults.set(isSfxMuted, forKey: Self.sfxMuteDefaultsKey)
      if isSfxMuted {
        bellPhraseTask?.cancel()
        bellPhraseTask = nil
      }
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
  private var sfxNodes: [AVAudioPlayerNode] = []
  private var nextSfxVoiceIndex = 0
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
  private var bellPhraseTask: Task<Void, Never>?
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

    guard ensureEngineReady(), !sfxNodes.isEmpty else { return }
    guard let buffer = resolveSfxBuffer(for: cue) else { return }
    let node = sfxNodes[nextSfxVoiceIndex]
    nextSfxVoiceIndex = (nextSfxVoiceIndex + 1) % sfxNodes.count
    node.scheduleBuffer(buffer, at: nil, options: .interrupts)
    if !node.isPlaying {
      node.play()
    }
  }

  public func playScaleDegree(_ degree: Int, octave: Int = 3) {
    bellPhraseTask?.cancel()
    bellPhraseTask = nil
    playSingleBellNote(degree: degree, octave: octave)
  }

  public func playScaleSequence(
    _ notes: [(degree: Int, octave: Int)],
    stepDuration: Duration = .milliseconds(85)
  ) {
    bellPhraseTask?.cancel()
    bellPhraseTask = nil
    guard !isSfxMuted, !notes.isEmpty else { return }

    playSingleBellNote(degree: notes[0].degree, octave: notes[0].octave)
    guard notes.count > 1 else { return }

    let remaining = Array(notes.dropFirst())
    bellPhraseTask = Task { [weak self] in
      for note in remaining {
        try? await Task.sleep(for: stepDuration)
        guard !Task.isCancelled, let self, !self.isSfxMuted else { return }
        self.playSingleBellNote(degree: note.degree, octave: note.octave)
      }
    }
  }

  private func playSingleBellNote(degree: Int, octave: Int) {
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
    setMusic(track, forceRestart: false)
  }

  public func setMusic(_ track: MusicTrack?, forceRestart: Bool) {
    if !forceRestart, track == activeMusicTrack {
      if track == nil || isMusicMuted || musicPlayer?.isPlaying == true {
        return
      }
    }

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
    bellPhraseTask?.cancel()
    bellPhraseTask = nil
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
    guard ensureAudioSessionConfigured(),
      let canonicalFormat = Self.makeCanonicalPCMFormat()
    else { return false }

    do {
      let audioEngine = engine ?? AVAudioEngine()
      let voices =
        sfxNodes.isEmpty
        ? (0..<Self.sfxVoicePoolCount).map { _ in AVAudioPlayerNode() }
        : sfxNodes
      let bell = bellNode ?? AVAudioPlayerNode()
      let varispeed = bellVarispeed ?? AVAudioUnitVarispeed()

      if engine == nil {
        for voice in voices {
          audioEngine.attach(voice)
          audioEngine.connect(voice, to: audioEngine.mainMixerNode, format: canonicalFormat)
        }
        audioEngine.attach(bell)
        audioEngine.attach(varispeed)
        audioEngine.connect(bell, to: varispeed, format: canonicalFormat)
        audioEngine.connect(varispeed, to: audioEngine.mainMixerNode, format: canonicalFormat)
      }

      try audioEngine.start()
      engine = audioEngine
      sfxNodes = voices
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
      if let loaded = Self.loadCanonicalPCMBuffer(from: foleyURL) {
        sfxBuffers[key] = loaded
        return loaded
      }
    }

    let resourceName = selectResourceName(for: cue)
    if let cached = sfxBuffers[resourceName] {
      return cached
    }
    if let url = AudioBundleResolver.sfxURL(named: resourceName),
      let loaded = Self.loadCanonicalPCMBuffer(from: url)
    {
      sfxBuffers[resourceName] = loaded
      return loaded
    }

    if let monoFormat = AVAudioFormat(
      standardFormatWithSampleRate: Self.canonicalSampleRate, channels: 1),
      let monoBuffer = ProceduralSoundPlayer.synthesizeBuffer(for: cue, format: monoFormat),
      let canonical = Self.convertToCanonicalFormat(monoBuffer)
    {
      sfxBuffers[resourceName] = canonical
      return canonical
    }
    return nil
  }

  private func resolveBellBuffer(for bell: BellTone) -> AVAudioPCMBuffer? {
    if let cached = bellBuffers[bell] {
      return cached
    }
    guard let url = AudioBundleResolver.url(for: bell),
      let loaded = Self.loadCanonicalPCMBuffer(from: url)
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

  static func makeCanonicalPCMFormat() -> AVAudioFormat? {
    AVAudioFormat(
      standardFormatWithSampleRate: canonicalSampleRate,
      channels: canonicalChannelCount
    )
  }

  static func loadCanonicalPCMBuffer(from url: URL) -> AVAudioPCMBuffer? {
    do {
      let file = try AVAudioFile(forReading: url)
      let frameCount = AVAudioFrameCount(file.length)
      guard frameCount > 0,
        let sourceBuffer = AVAudioPCMBuffer(
          pcmFormat: file.processingFormat, frameCapacity: frameCount)
      else { return nil }
      try file.read(into: sourceBuffer)
      return convertToCanonicalFormat(sourceBuffer)
    } catch {
      return nil
    }
  }

  static func convertToCanonicalFormat(_ sourceBuffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
    guard let targetFormat = makeCanonicalPCMFormat() else { return nil }
    let srcFormat = sourceBuffer.format
    if srcFormat.sampleRate == targetFormat.sampleRate,
      srcFormat.channelCount == targetFormat.channelCount,
      srcFormat.commonFormat == targetFormat.commonFormat,
      srcFormat.isInterleaved == targetFormat.isInterleaved
    {
      return sourceBuffer
    }
    guard let converter = AVAudioConverter(from: srcFormat, to: targetFormat) else { return nil }
    let ratio = targetFormat.sampleRate / max(1, srcFormat.sampleRate)
    let estimatedFrames = AVAudioFrameCount(ceil(Double(sourceBuffer.frameLength) * ratio)) + 64
    guard
      let outputBuffer = AVAudioPCMBuffer(
        pcmFormat: targetFormat, frameCapacity: max(1, estimatedFrames))
    else { return nil }

    var didProvideInput = false
    var conversionError: NSError?
    let status = converter.convert(to: outputBuffer, error: &conversionError) { _, outStatus in
      if didProvideInput {
        outStatus.pointee = .endOfStream
        return nil
      }
      didProvideInput = true
      outStatus.pointee = .haveData
      return sourceBuffer
    }
    guard conversionError == nil,
      status == .haveData || status == .inputRanDry || status == .endOfStream,
      outputBuffer.frameLength > 0
    else { return nil }
    return outputBuffer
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
