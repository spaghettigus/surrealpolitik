import Foundation
import GameCore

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

/// Pure pitch-mapping helper for selecting the closest bell sample and varispeed rate,
/// plus rpglms-style selection degrees and correct/incorrect/deadlock chime phrases.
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

  /// Maps the 5 Horseshoe ideologies to pentatonic scale degrees (1, 2, 3, 5, 6) in the active key
  /// so tapping slices around the dial always sounds musical regardless of track key.
  public static func selectionDegree(for ideology: Ideology) -> Int {
    switch ideology {
    case .radical: 1
    case .liberal: 2
    case .moderate: 3
    case .conservative: 5
    case .reactionary: 6
    }
  }

  /// Ascending bright chime played on winning ("correct") turn and match outcomes.
  public static let correctResultPhrase: [(degree: Int, octave: Int)] = [
    (1, 3), (3, 3), (5, 3), (1, 4),
  ]

  /// Descending cadence played on losing ("incorrect") turn and match outcomes.
  public static let incorrectResultPhrase: [(degree: Int, octave: Int)] = [
    (3, 3), (2, 3), (1, 3),
  ]

  /// Neutral open-fifth chime played on deadlock tie outcomes.
  public static let deadlockResultPhrase: [(degree: Int, octave: Int)] = [
    (1, 3), (5, 3),
  ]
}

/// Deterministic no-repeat shuffle-bag playlist for debate floor music.
/// Every song in `tracks` plays once before any track repeats, and the first track of each
/// newly shuffled refill never duplicates the track that just finished.
public nonisolated struct DebatePlaylistShuffleBag: Sendable {
  public let tracks: [MusicTrack]
  private var remaining: [MusicTrack] = []
  private var lastDrawn: MusicTrack?
  private var rng: SeededRandomNumberGenerator

  public init(
    tracks: [MusicTrack] = MusicTrack.debatePlaylist,
    seed: UInt64
  ) {
    self.tracks = tracks.isEmpty ? [.debateFloorBattle] : tracks
    self.rng = SeededRandomNumberGenerator(seed: seed == 0 ? 1 : seed)
  }

  public mutating func next() -> MusicTrack {
    if remaining.isEmpty {
      var bag = tracks
      if bag.count > 1 {
        for idx in stride(from: bag.count - 1, through: 1, by: -1) {
          let swapIdx = Int(rng.next() % UInt64(idx + 1))
          if swapIdx != idx {
            bag.swapAt(idx, swapIdx)
          }
        }
        // Prevent a boundary repeat where the new bag's first pop (`bag.last`) equals `lastDrawn`.
        if let lastDrawn, bag.last == lastDrawn {
          bag.swapAt(0, bag.count - 1)
        }
      }
      remaining = bag
    }
    let track = remaining.removeLast()
    lastDrawn = track
    return track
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
  public static let menuTrack: MusicTrack = .parlorPrelude
  public static let queueTrack: MusicTrack = .chamberWaitingBed
  public static let gameOverTrack: MusicTrack = .mastheadCelebration
  public static let debatePlaylist: [MusicTrack] = [
    .debateFloorBattle,
    .broadsheetMarch,
    .velvetCaucus,
    .midnightFilibuster,
    .parlorWaltz,
  ]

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
    case .mastheadCelebration, .campaignStinger: 150
    case .chamberWaitingBed, .debateFloorBattle: 170
    case .parlorPrelude, .broadsheetMarch: 120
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
