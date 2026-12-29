import Foundation

/// Musical keys used by the bundled soundtrack and pitched bell feedback.
public nonisolated enum MusicalKey: String, CaseIterable, Codable, Hashable, Sendable {
  case cMajor
  case bDorian
  case bFlatMinor

  /// Root MIDI note in octave 3 (`C3 = 48`, `B3 = 47` for B Dorian, `Bb3 = 46` for Bb minor).
  private var octave3RootMidi: Int {
    switch self {
    case .cMajor: 48
    case .bDorian: 47
    case .bFlatMinor: 46
    }
  }

  /// Semitone offsets for the 7 diatonic scale degrees (1-based).
  private var scaleIntervals: [Int] {
    switch self {
    case .cMajor: [0, 2, 4, 5, 7, 9, 11]
    case .bDorian: [0, 2, 3, 5, 7, 9, 10]
    case .bFlatMinor: [0, 2, 3, 5, 7, 8, 10]
    }
  }

  /// Returns the MIDI note number for a 1-based scale degree and octave.
  public func midiNote(degree: Int, octave: Int = 3) -> Int {
    let zeroBased = degree - 1
    let octaveShift = zeroBased >= 0 ? zeroBased / 7 : (zeroBased - 6) / 7
    let scaleIndex = ((zeroBased % 7) + 7) % 7
    return octave3RootMidi + (octave - 3 + octaveShift) * 12 + scaleIntervals[scaleIndex]
  }
}

/// The 11 recorded C-major bell samples bundled in `Resources/Audio/Tones/`.
public nonisolated enum BellTone: String, CaseIterable, Codable, Hashable, Sendable {
  case c3
  case d3
  case e3
  case f3
  case g3
  case b3
  case c4
  case d4
  case e4
  case f4
  case g4

  public var resourceName: String { "bell_\(rawValue)" }
  public static let subdirectory = "Audio/Tones"

  public var midiNote: Int {
    switch self {
    case .c3: 48
    case .d3: 50
    case .e3: 52
    case .f3: 53
    case .g3: 55
    case .b3: 59
    case .c4: 60
    case .d4: 62
    case .e4: 64
    case .f4: 65
    case .g4: 67
    }
  }
}

/// Result of mapping a scale degree in a `MusicalKey` to the nearest recorded `BellTone`.
public nonisolated struct BellPitchResolution: Equatable, Sendable {
  public let bell: BellTone
  public let targetMidiNote: Int
  public let semitoneShift: Int
  public let playbackRate: Double

  public init(bell: BellTone, targetMidiNote: Int, semitoneShift: Int, playbackRate: Double) {
    self.bell = bell
    self.targetMidiNote = targetMidiNote
    self.semitoneShift = semitoneShift
    self.playbackRate = playbackRate
  }
}

/// Pure pitch-mapping helper for selecting the closest bell sample and varispeed rate.
public nonisolated enum BellPitchMapping: Sendable {
  public static func resolve(
    degree: Int,
    octave: Int = 3,
    key: MusicalKey
  ) -> BellPitchResolution {
    let targetMidi = key.midiNote(degree: degree, octave: octave)
    let nearest =
      BellTone.allCases.min { lhs, rhs in
        let lhsDistance = abs(targetMidi - lhs.midiNote)
        let rhsDistance = abs(targetMidi - rhs.midiNote)
        if lhsDistance != rhsDistance {
          return lhsDistance < rhsDistance
        }
        return lhs.midiNote < rhs.midiNote
      } ?? .c3
    let semitoneShift = targetMidi - nearest.midiNote
    let rate = pow(2.0, Double(semitoneShift) / 12.0)
    return BellPitchResolution(
      bell: nearest,
      targetMidiNote: targetMidi,
      semitoneShift: semitoneShift,
      playbackRate: rate
    )
  }
}

/// Mastered 1920s editorial theater music tracks and one-shot stingers in `Resources/Audio/Music/`.
public nonisolated enum MusicTrack: String, CaseIterable, Codable, Hashable, Sendable {
  case mastheadCelebration
  case chamberWaitingBed
  case debateFloorBattle
  case parlorPrelude
  case parlorWaltz
  case broadsheetMarch
  case velvetCaucus
  case midnightFilibuster
  case campaignStinger

  public static let subdirectory = "Audio/Music"

  public var resourceName: String {
    switch self {
    case .mastheadCelebration: "masthead_celebration"
    case .chamberWaitingBed: "chamber_waiting_bed"
    case .debateFloorBattle: "debate_floor_battle"
    case .parlorPrelude: "parlor_prelude"
    case .parlorWaltz: "parlor_waltz"
    case .broadsheetMarch: "broadsheet_march"
    case .velvetCaucus: "velvet_caucus"
    case .midnightFilibuster: "midnight_filibuster"
    case .campaignStinger: "campaign_stinger"
    }
  }

  public var key: MusicalKey {
    switch self {
    case .mastheadCelebration, .parlorPrelude, .parlorWaltz, .broadsheetMarch, .velvetCaucus,
      .campaignStinger:
      .cMajor
    case .chamberWaitingBed, .debateFloorBattle:
      .bDorian
    case .midnightFilibuster:
      .bFlatMinor
    }
  }

  public var bpm: Int {
    switch self {
    case .mastheadCelebration: 150
    case .chamberWaitingBed, .debateFloorBattle: 170
    case .parlorPrelude, .broadsheetMarch, .campaignStinger: 120
    case .parlorWaltz, .midnightFilibuster: 100
    case .velvetCaucus: 130
    }
  }

  public var loopStartSeconds: TimeInterval {
    switch self {
    case .mastheadCelebration: 12.800
    case .debateFloorBattle: 11.294118
    case .chamberWaitingBed, .parlorPrelude, .parlorWaltz, .broadsheetMarch, .velvetCaucus,
      .midnightFilibuster, .campaignStinger:
      0.0
    }
  }

  public var isStinger: Bool {
    self == .campaignStinger
  }

  public var stingerDurationSeconds: TimeInterval? {
    isStinger ? 10.4 : nil
  }

  public var riserLeadSeconds: TimeInterval {
    isStinger ? 0.800 : 0.0
  }
}

/// How multi-variant cues select an asset on each playback.
public nonisolated enum SoundCueSelectionMode: Sendable {
  case single
  case roundRobin
  case random
}

/// Resolves bundled `.m4a` audio URLs whether SwiftPM preserves subdirectories or flattens `Resources/`.
public nonisolated enum AudioBundleResolver: Sendable {
  public static let sfxSubdirectory = "Audio/SFX"

  public static func url(forResource name: String, subdirectory: String) -> URL? {
    Bundle.module.url(forResource: name, withExtension: "m4a", subdirectory: subdirectory)
      ?? Bundle.module.url(forResource: name, withExtension: "m4a")
  }

  public static func url(for track: MusicTrack) -> URL? {
    url(forResource: track.resourceName, subdirectory: MusicTrack.subdirectory)
  }

  public static func url(for bell: BellTone) -> URL? {
    url(forResource: bell.resourceName, subdirectory: BellTone.subdirectory)
  }

  public static func foleyOverrideURL(for cue: SoundCue) -> URL? {
    url(forResource: cue.foleyOverrideResourceName, subdirectory: sfxSubdirectory)
  }

  public static func sfxURL(named resourceName: String) -> URL? {
    url(forResource: resourceName, subdirectory: sfxSubdirectory)
  }
}
