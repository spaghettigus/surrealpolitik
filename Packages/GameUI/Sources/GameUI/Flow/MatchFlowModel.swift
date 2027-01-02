import Foundation
import GameClient
import GameCore
import Observation

/// Active top-level screen in the Surrealpolitik V2 flow.
public nonisolated enum MatchFlowScreen: Equatable, Sendable {
  case home
  case quiz
  case quizResult
  case customizer
  case debate
  case result
  case league
  case passHub
  case partyHQ
}

/// Modal Gazette sheet overlays presented over `MatchResultView`.
public nonisolated enum ResultOverlaySheet: String, Equatable, Hashable, Sendable {
  case passInfo
  case rematchHint
}

/// Snapshot of Election Pass progression earned from a completed match, powering the
/// tappable staged XP bar and Season Pass Info Gazette sheet on `MatchResultView`.
public nonisolated struct PassMatchRewardSummary: Equatable, Hashable, Sendable {
  /// Three-milestone staged progress window rendered on the Pass XP bar.
  public nonisolated struct StagedTrack: Equatable, Hashable, Sendable {
    public let leftLevel: Int
    public let midLevel: Int
    public let rightLevel: Int
    public let priorFraction: Double
    public let newFraction: Double

    public init(
      leftLevel: Int,
      midLevel: Int,
      rightLevel: Int,
      priorFraction: Double,
      newFraction: Double
    ) {
      self.leftLevel = leftLevel
      self.midLevel = midLevel
      self.rightLevel = rightLevel
      self.priorFraction = priorFraction
      self.newFraction = newFraction
    }
  }

  public let seasonId: String
  public let seasonTitle: String
  public let seasonSubtitle: String
  public let previousPoints: Int
  public let newPoints: Int
  public let previousLevel: Int
  public let newLevel: Int
  public let maxLevel: Int
  public let levelThresholds: [Int]
  public let unlockedTitles: [String]
  public let nextLevelUnlockTitles: [String]
  public let ownsPass: Bool
  public let currentLevelFloorPoints: Int
  public let nextLevelThresholdPoints: Int?

  public init(
    seasonId: String,
    seasonTitle: String = PassCatalog.season1.title,
    seasonSubtitle: String = PassCatalog.season1.subtitle,
    previousPoints: Int,
    newPoints: Int,
    previousLevel: Int,
    newLevel: Int,
    maxLevel: Int = PassCatalog.season1.maxLevel,
    levelThresholds: [Int] = PassCatalog.season1.levelThresholds,
    unlockedTitles: [String],
    nextLevelUnlockTitles: [String] = [],
    ownsPass: Bool,
    currentLevelFloorPoints: Int,
    nextLevelThresholdPoints: Int?
  ) {
    self.seasonId = seasonId
    self.seasonTitle = seasonTitle
    self.seasonSubtitle = seasonSubtitle
    self.previousPoints = previousPoints
    self.newPoints = newPoints
    self.previousLevel = previousLevel
    self.newLevel = newLevel
    self.maxLevel = max(1, maxLevel)
    self.levelThresholds = levelThresholds
    self.unlockedTitles = unlockedTitles
    self.nextLevelUnlockTitles = nextLevelUnlockTitles
    self.ownsPass = ownsPass
    self.currentLevelFloorPoints = currentLevelFloorPoints
    self.nextLevelThresholdPoints = nextLevelThresholdPoints
  }

  public var pointsGained: Int {
    max(0, newPoints - previousPoints)
  }

  public var didLevelUp: Bool {
    newLevel > previousLevel
  }

  public var previousProgressFraction: Double {
    guard let next = nextLevelThresholdPoints, next > currentLevelFloorPoints else {
      return 1.0
    }
    if didLevelUp {
      return 0.0
    }
    let span = Double(next - currentLevelFloorPoints)
    return min(1.0, max(0.0, Double(previousPoints - currentLevelFloorPoints) / span))
  }

  public var newProgressFraction: Double {
    if didLevelUp {
      return 1.0
    }
    guard let next = nextLevelThresholdPoints, next > currentLevelFloorPoints else {
      return 1.0
    }
    let span = Double(next - currentLevelFloorPoints)
    return min(1.0, max(0.0, Double(newPoints - currentLevelFloorPoints) / span))
  }

  /// Computes a deterministic 3-milestone, 2-stage progress window centered around the player's
  /// active level transition so level-ups sweep visibly across the crossed stage node.
  /// Expects a non-empty ascending `levelThresholds` array (returns zero progress safely when empty).
  public var stagedTrack: StagedTrack {
    guard !levelThresholds.isEmpty else {
      return StagedTrack(leftLevel: 0, midLevel: 1, rightLevel: 2, priorFraction: 0, newFraction: 0)
    }
    let cap = max(2, maxLevel)
    let left: Int
    if newLevel >= cap {
      left = cap - 2
    } else if newLevel == 0 {
      left = 0
    } else if didLevelUp {
      left = newLevel - 1
    } else if newLevel + 1 >= cap {
      left = cap - 2
    } else {
      left = newLevel
    }
    let mid = left + 1
    let right = left + 2

    func threshold(for level: Int) -> Int {
      guard level > 0 else { return 0 }
      let idx = min(level - 1, levelThresholds.count - 1)
      return levelThresholds[idx]
    }

    let t0 = threshold(for: left)
    let t1 = threshold(for: mid)
    let t2 = threshold(for: right)

    func mapPoints(_ pts: Int) -> Double {
      if pts <= t0 { return 0.0 }
      if t2 > t0, pts >= t2 { return 1.0 }
      if pts <= t1 {
        let span = max(1, t1 - t0)
        return 0.5 * Double(pts - t0) / Double(span)
      }
      let span = max(1, t2 - t1)
      return 0.5 + 0.5 * Double(pts - t1) / Double(span)
    }

    let prior = min(1.0, max(0.0, mapPoints(previousPoints)))
    let mappedNew = min(1.0, max(0.0, mapPoints(newPoints)))
    let resolvedNew =
      didLevelUp && newLevel == mid ? max(0.53, mappedNew) : max(prior, mappedNew)

    return StagedTrack(
      leftLevel: left,
      midLevel: mid,
      rightLevel: right,
      priorFraction: prior,
      newFraction: min(1.0, resolvedNew)
    )
  }
}

/// Theatrical 2-beat cadence during Turn Reveal:
/// - `.openingSpeaker`: First speaker delivers their stance clipping & quote (countered side on
///   decisive turns, deterministic `(turnIndex + seed) % 2` on deadlocks) while the rival watches.
/// - `.verdict`: Winner rebuts with counter clipping, stacked bonus badges, 50/50 poll swing,
///   v9.2/v9.3 Rive reaction triggers, and key-matched result bell phrase.
public nonisolated enum MatchRevealBeat: Equatable, Hashable, Sendable {
  case openingSpeaker
  case verdict
}

/// Structured broadsheet speech clipping rendered on stage during Beat 1 or Beat 2 of Turn Reveal.
public nonisolated struct RevealSpeechCard: Equatable, Hashable, Sendable {
  public let speaker: RelativeWinner
  public let speakerLabel: String
  public let ideologyName: String?
  public let modifierBadges: [String]
  public let verdictRuleBadge: String?
  public let accessibilityRuleSummary: String?
  public let deltaBadge: String?
  public let line: String
  public let isCounterRebuttal: Bool
  public let isBetrayal: Bool

  public init(
    speaker: RelativeWinner,
    speakerLabel: String,
    ideologyName: String?,
    modifierBadges: [String],
    verdictRuleBadge: String? = nil,
    accessibilityRuleSummary: String? = nil,
    deltaBadge: String? = nil,
    line: String,
    isCounterRebuttal: Bool,
    isBetrayal: Bool = false
  ) {
    self.speaker = speaker
    self.speakerLabel = speakerLabel
    self.ideologyName = ideologyName
    self.modifierBadges = modifierBadges
    self.verdictRuleBadge = verdictRuleBadge
    self.accessibilityRuleSummary = accessibilityRuleSummary
    self.deltaBadge = deltaBadge
    self.line = line
    self.isCounterRebuttal = isCounterRebuttal
    self.isBetrayal = isBetrayal
  }
}

/// Dialog state shown when an active online debate's connection stops permanently.
public nonisolated struct ConnectionStoppedNotice: Equatable, Sendable {
  public let message: String
  public let canRetry: Bool

  public init(message: String, canRetry: Bool) {
    self.message = message
    self.canRetry = canRetry
  }
}

/// Deterministic launch arguments for UI tests and multi-device screenshot capture.
public nonisolated struct MatchLaunchConfiguration: Equatable, Sendable {
  public let initialSeed: UInt64?
  public let initialStage: String?
  public let arenaPreset: String?
  public let curtainTint: String?
  public let chromeOverride: String?

  public init(
    initialSeed: UInt64? = nil,
    initialStage: String? = nil,
    arenaPreset: String? = nil,
    curtainTint: String? = nil,
    chromeOverride: String? = nil
  ) {
    self.initialSeed = initialSeed
    self.initialStage = initialStage
    self.arenaPreset = arenaPreset
    self.curtainTint = curtainTint
    self.chromeOverride = chromeOverride
  }

  public var resolvedChromeIdOverride: String? {
    #if DEBUG
      switch chromeOverride {
      case "fineCotton": StageCatalog.fineCottonChromeId
      case "gildedParchment": StageCatalog.parchmentGildedChromeId
      case "velvetPlaybill": StageCatalog.velvetPlaybillChromeId
      default: nil
      }
    #else
      return nil
    #endif
  }

  public var resolvedArenaMetrics: DebateArenaMetrics {
    #if DEBUG
      let base: DebateArenaMetrics =
        switch arenaPreset {
        case "expandingCurtain":
          .expandingCurtain
        case "hangingSign":
          .hangingSign
        case "marqueeBanner":
          .marqueeBanner
        case "hangingLinenSign", "frosted", nil:
          .hangingLinenSign
        case "broadsheetCurtain":
          .broadsheetCurtain
        case "dualCurtain", "sheer":
          .dualCurtain
        case "velvetCurtain", "belowDial":
          .velvetCurtain
        default:
          .hangingLinenSign
        }
      switch curtainTint {
      case "linen":
        return base.withCurtainPalette(.archivalLinen)
      case "parchment":
        return base.withCurtainPalette(.gildedParchment)
      case "crimson":
        return base.withCurtainPalette(.operaCrimson)
      case "emerald":
        return base.withCurtainPalette(.parlorEmerald)
      case "cobalt":
        return base.withCurtainPalette(.midnightCobalt)
      default:
        return base
      }
    #else
      return .hangingLinenSign
    #endif
  }

  public static func fromProcessArguments(
    _ arguments: [String] = ProcessInfo.processInfo.arguments
  ) -> MatchLaunchConfiguration {
    var seed: UInt64?
    #if DEBUG
      var stage: String?
      var preset: String?
      var tint: String?
      var chromeOverride: String?
    #else
      let stage: String? = nil
      let preset: String? = nil
      let tint: String? = nil
      let chromeOverride: String? = nil
    #endif

    var index = 0
    while index < arguments.count {
      let arg = arguments[index]
      #if DEBUG
        if arg == "--surrealpolitik-seed", index + 1 < arguments.count {
          seed = UInt64(arguments[index + 1])
          index += 2
          continue
        } else if arg == "--surrealpolitik-stage", index + 1 < arguments.count {
          stage = arguments[index + 1]
          index += 2
          continue
        } else if arg == "--surrealpolitik-arena-preset", index + 1 < arguments.count {
          preset = arguments[index + 1]
          index += 2
          continue
        } else if arg == "--surrealpolitik-curtain-tint", index + 1 < arguments.count {
          tint = arguments[index + 1]
          index += 2
          continue
        } else if arg == "--surrealpolitik-chrome", index + 1 < arguments.count {
          chromeOverride = arguments[index + 1]
          index += 2
          continue
        }
      #endif
      index += 1
    }

    return MatchLaunchConfiguration(
      initialSeed: seed,
      initialStage: stage,
      arenaPreset: preset,
      curtainTint: tint,
      chromeOverride: chromeOverride
    )
  }
}

/// Exact integer half-point formatting at the UI boundary. Never uses `Double`.
public nonisolated enum HalfPointFormatter {
  public static func formatScore(_ halfPoints: Int) -> String {
    let isNegative = halfPoints < 0
    let magnitude = abs(halfPoints)
    let whole = magnitude / 2
    let decimal = magnitude.isMultiple(of: 2) ? 0 : 5
    return isNegative ? "-\(whole).\(decimal)" : "\(whole).\(decimal)"
  }

  public static func formatScore(_ halfPoints: Int, rules: RuleSet) -> String {
    if rules.usePollTugOfWar {
      if halfPoints.isMultiple(of: 2) {
        return "\(halfPoints / 2)%"
      }
      return "\(formatScore(halfPoints))%"
    }
    if rules.useDualPartyScoring && halfPoints.isMultiple(of: 2) {
      return "\(halfPoints / 2)"
    }
    return formatScore(halfPoints)
  }

  public static func formatDelta(_ halfPoints: Int) -> String {
    if halfPoints == 0 {
      return "0.0"
    }
    let formatted = formatScore(abs(halfPoints))
    return halfPoints > 0 ? "+\(formatted)" : "-\(formatted)"
  }

  public static func formatDelta(_ halfPoints: Int, rules: RuleSet) -> String {
    if rules.usePollTugOfWar {
      if halfPoints == 0 { return "0%" }
      if halfPoints.isMultiple(of: 2) {
        let whole = halfPoints / 2
        return whole > 0 ? "+\(whole)%" : "\(whole)%"
      }
      return "\(formatDelta(halfPoints))%"
    }
    if rules.useDualPartyScoring && halfPoints.isMultiple(of: 2) {
      let whole = halfPoints / 2
      if whole == 0 { return "0" }
      return whole > 0 ? "+\(whole)" : "\(whole)"
    }
    return formatDelta(halfPoints)
  }

  /// Compact win-payoff format used on pinwheel slices (`+7`, `+5`, `+2`, `+0.5`).
  public static func formatCompactWin(_ halfPoints: Int) -> String {
    guard halfPoints > 0 else { return "0" }
    let whole = halfPoints / 2
    if halfPoints.isMultiple(of: 2) {
      return "+\(whole)"
    }
    return "+\(whole).5"
  }

  /// Signed modifier format (`+1`, `-1`, `0`) for schedule metrics and breakdowns.
  public static func formatSignedModifier(_ halfPoints: Int) -> String {
    if halfPoints == 0 { return "0" }
    if halfPoints.isMultiple(of: 2) {
      let whole = halfPoints / 2
      return whole > 0 ? "+\(whole)" : "\(whole)"
    }
    return formatDelta(halfPoints)
  }

  public static func formatMultiplier(halfPoints: Int) -> String {
    guard halfPoints > 0 else { return "0×" }
    let whole = halfPoints / 2
    if halfPoints.isMultiple(of: 2) {
      return "\(whole)×"
    }
    return "\(whole).5×"
  }

  /// Exact integer-rounded average points per turn from integer half-points and turn count.
  public static func formatAveragePoints(halfPoints: Int, turns: Int) -> String {
    guard turns > 0 else { return "0.00" }
    let isNegative = halfPoints < 0
    let mag = abs(halfPoints)
    let hundredths = (mag * 100 + turns) / (2 * turns)
    let whole = hundredths / 100
    let frac = hundredths % 100
    let formatted = "\(whole).\(frac < 10 ? "0" : "")\(frac)"
    return isNegative ? "-\(formatted)" : formatted
  }
}

/// Screen state for the whole Surrealpolitik experience. A `MatchDriving` runs the match itself and
/// reports back through `handle(_:)`.
@MainActor
@Observable
public final class MatchFlowModel {
  public private(set) var screen: MatchFlowScreen = .home
  public private(set) var isShowingRoadmap: Bool = false
  public private(set) var isShowingHelpSheet: Bool = false
  public private(set) var isShowingTitleSplash: Bool
  public private(set) var titleSplashAutoDismissDuration: Duration? = .milliseconds(1_350)
  public private(set) var activeDebateTrack: MusicTrack?
  /// First-time player milestones persisted per account key for lightweight in-place guidance.
  public private(set) var hasCompletedQuiz: Bool = false
  public private(set) var hasCompletedFirstTurn: Bool = false
  /// Current theatrical reveal beat (`.openingSpeaker` -> `.verdict`) while `isRevealingTurn == true`.
  public private(set) var revealBeat: MatchRevealBeat = .verdict
  /// Deterministic speaker who takes the mic during Beat 1 (`.openingSpeaker`).
  public private(set) var revealOpeningSpeaker: RelativeWinner = .none
  /// Optional debug launch-argument arena override; nil in normal runs so `theme.debateArena` drives layout.
  public let debugArenaPresetOverride: DebateArenaMetrics?
  public var arenaMetrics: DebateArenaMetrics {
    debugArenaPresetOverride ?? .frostedEditorial
  }

  // Candidate profile & opponent setup
  public private(set) var playerLook: CandidateLook = .boarMagnate
  public private(set) var customizerPreviewLook: CandidateLook?
  public private(set) var playerStageLook: StageLook = .standardBroadsheet
  public private(set) var customizerPreviewStageLook: StageLook?
  public private(set) var opponentLook: CandidateLook = .vultureSenator
  public private(set) var playerBases: CategoryBaseProfile = .defaultSurrealProfile
  public private(set) var playerPartyId: String = PoliticalPartyCatalog.hornedUpID
  public private(set) var selectedStrategy: ComputerStrategy = .strategist

  public var activeParty: PoliticalParty {
    PoliticalPartyCatalog.resolve(partyId: playerPartyId, for: playerBases)
  }

  /// Active party for the current match seat (respects Custom Friend Match round-only party picks
  /// without mutating the player's seasonal `activeParty`).
  public var matchYourParty: PoliticalParty {
    visibleState?.myPartyId.flatMap { PoliticalPartyCatalog.party(id: $0) } ?? activeParty
  }

  public var opponentParty: PoliticalParty? {
    visibleState?.opponentPartyId.flatMap { PoliticalPartyCatalog.party(id: $0) }
  }
  public private(set) var customizerPreviewPose: CandidatePose = .idle
  /// Current player Content Pass entitlements (updated from server / StoreKit in Steps 5-6).
  public private(set) var passEntitlements: [String: PassEntitlement] = [:]
  /// Completed human debate counts keyed by `"<slot>:<itemId>"` or `"stage:<themeId>"`.
  public private(set) var itemMastery: [String: Int] = [:]
  /// Non-silent Wardrobe notice surfaced whenever swapping an item/theme resets an unmastered ink.
  public private(set) var wardrobeStatusNotice: String?
  #if DEBUG
    /// Debug preview override for Party HQ trailing-standings chronicle capture.
    public private(set) var debugPartyHQTrailingPreview: Bool = false
    /// Debug preview override for deterministic Party Boss pose capture.
    public private(set) var debugPartyHQBossPoseOverride: CandidatePose?
  #endif

  /// Count of unmastered custom inks persisted on the player's saved look/stage (for example from
  /// an earlier build before Printing Press Mastery shipped). Never silently rewritten; surfaced
  /// explicitly in Wardrobe with a 1-tap `RESET INKS` action.
  public var savedUnmasteredInkCount: Int {
    ObjectMasteryEngine.unmasteredInkReasons(
      look: playerLook,
      stageLook: playerStageLook,
      mastery: itemMastery
    ).count
  }

  /// Live look rendered on stage in Wardrobe (includes any locked Pass audition items).
  public var activeWardrobeLook: CandidateLook {
    customizerPreviewLook ?? playerLook
  }

  /// Live modular stage rendered in Wardrobe (includes any locked Season 1 stage preview).
  public var activeWardrobeStageLook: StageLook {
    customizerPreviewStageLook ?? playerStageLook
  }

  /// Active player's live 5-slot Stage & UI/UX presentation across every screen.
  public var currentStageLook: StageLook {
    screen == .customizer ? activeWardrobeStageLook : playerStageLook
  }

  /// Stage presentation active during the current debate: 100% active player's Theater, Lighting,
  /// UI Chrome, Pinwheel, and Podium, plus the opponent's personal Podium beside their Avatar.
  public var activeMatchStage: ClientMatchStage {
    ClientMatchStage(
      host: .you,
      activeThemeId: playerStageLook.themeId,
      activeLightingId: playerStageLook.lightingId,
      activeChromeId: playerStageLook.chromeId,
      activePinwheelId: playerStageLook.pinwheelId,
      yourPodiumId: playerStageLook.podiumId,
      opponentPodiumId: board?.stage.opponentPodiumId ?? StageCatalog.broadsheetLecternId
    )
  }

  /// Locked Content Pass wearable items currently auditioned live in Wardrobe.
  public var previewedLockedPassItems: [CosmeticItem] {
    activeWardrobeLook.lockedPassItems(entitlements: passEntitlements)
  }

  /// Locked Content Pass emotes currently auditioned live in Wardrobe.
  public var previewedLockedPassEmotes: [EmoteItem] {
    activeWardrobeLook.lockedPassEmotes(entitlements: passEntitlements)
  }

  public var previewedLockedStageCount: Int {
    activeWardrobeStageLook.lockedStageUnlocks(entitlements: passEntitlements).count
  }

  public var previewedUnmasteredInkCount: Int {
    ObjectMasteryEngine.unmasteredInkReasons(
      look: activeWardrobeLook,
      stageLook: activeWardrobeStageLook,
      mastery: itemMastery
    ).count
  }

  public var previewedLockedCount: Int {
    activeWardrobeLook.lockedPassCount(entitlements: passEntitlements)
      + previewedLockedStageCount
      + previewedUnmasteredInkCount
  }

  public var isPreviewingLockedPassItems: Bool {
    previewedLockedCount > 0
  }

  // Active match state
  public private(set) var board: MatchBoard?
  public private(set) var matchEnding: MatchEnding?
  public private(set) var focusedIdeology: Ideology?
  public private(set) var lastResolution: VisibleTurnResolution?
  public private(set) var gameplayErrorMessage: String?
  public private(set) var lookPersistenceError: String?
  public private(set) var stagePersistenceError: String?
  public private(set) var profilePersistenceError: String?

  /// Combined active error/persistence notice displayed across all screens.
  public var errorMessage: String? {
    let parts = [
      gameplayErrorMessage,
      partySelectionError,
      lookPersistenceError,
      stagePersistenceError,
      profilePersistenceError,
    ].compactMap { $0 }
    return parts.isEmpty ? nil : parts.joined(separator: " ")
  }

  // Online match state; an offline match leaves these at their defaults
  public private(set) var isOnlineSession: Bool = false
  public private(set) var isSearchingOnline: Bool = false
  public private(set) var isShowingForfeitConfirm: Bool = false
  public private(set) var connectionStoppedNotice: ConnectionStoppedNotice?
  public private(set) var linkStatus: LinkStatus = .idle
  public private(set) var queueProgress: QueueProgress?
  public private(set) var isOpponentConnected: Bool = true
  /// The turn whose pick the driver has confirmed but not yet resolved.
  public private(set) var lockedTurnIndex: Int?
  public private(set) var opponentLockedTurnIndex: Int?

  // v4 Rematch series & Rival Report Card state
  public private(set) var rematchSeries: VisibleRematchSeries?
  public private(set) var rematchWindowDeadline: ContinuousClock.Instant?
  public private(set) var incomingRematchOffer: ClientRematchOffer?
  public private(set) var didSendRematchOffer: Bool = false
  public private(set) var rematchStatusNotice: String?
  public private(set) var isRematchUnavailable: Bool = false
  public private(set) var isShowingRivalReportCard: Bool = false
  public private(set) var isShowingElectionSplash: Bool = false
  public private(set) var electionSplashAutoDismissDuration: Duration? = .seconds(4.5)
  public private(set) var isSubmittingPartySelection: Bool = false
  public private(set) var partySelectionError: String?
  /// Non-nil briefly after claiming a party ticket while the "ADMITTED TO THE ROLLS" wax seal stamps.
  public private(set) var admittedPartyCharterId: String?
  public private(set) var isShowingPracticeSetup: Bool = false
  /// Election Pass reward delta captured after a completed match for `MatchResultView`'s staged XP bar.
  public private(set) var latestPassReward: PassMatchRewardSummary?
  /// Active Front-Page Gazette info modal presented over `MatchResultView` (Season Pass info or Double Down hint).
  public private(set) var activeResultOverlay: ResultOverlaySheet?
  /// Brief non-blocking Front-Page Extra Masthead flashed on Double Down 2× / REALPOLITIK 3× start.
  public private(set) var rematchEscalationKicker: String?
  public private(set) var rematchEscalationTitle: String?
  public private(set) var rematchEscalationSubtitle: String?
  public private(set) var isRematchEscalationRealpolitik: Bool = false

  // Monotonic VoiceOver announcement trigger (posted by SwiftUI views via AccessibilityNotification)
  public private(set) var accessibilityAnnouncementCount: Int = 0
  public private(set) var accessibilityAnnouncementText: String = ""

  // Alignment Quiz state (21 questions across 7 arenas + post-quiz party reveal)
  public private(set) var quizQuestions: [AlignmentQuizQuestion] = []
  public private(set) var quizIndex: Int = 0
  public private(set) var quizAnswers: [String: Ideology] = [:]
  public private(set) var latestQuizEvaluation: QuizEvaluation?
  public private(set) var selectedPartyIdInReveal: String?

  // Audio state
  public private(set) var isMuted: Bool = false

  // Monotonic animation & haptic counters
  public private(set) var playerShoutCount: Int = 0
  public private(set) var playerWinCount: Int = 0
  public private(set) var playerLoseCount: Int = 0
  public private(set) var playerFlipFlopCount: Int = 0
  public private(set) var playerClashCount: Int = 0
  public private(set) var playerAuthenticMirrorCount: Int = 0
  public private(set) var playerPollSweepCount: Int = 0
  public private(set) var opponentShoutCount: Int = 0
  public private(set) var opponentWinCount: Int = 0
  public private(set) var opponentLoseCount: Int = 0
  public private(set) var opponentFlipFlopCount: Int = 0
  public private(set) var opponentClashCount: Int = 0
  public private(set) var opponentAuthenticMirrorCount: Int = 0
  public private(set) var opponentPollSweepCount: Int = 0
  public private(set) var stageGagTriggerCount: Int = 0
  public private(set) var verdictAutoAdvanceStartedAt: ContinuousClock.Instant?
  public private(set) var verdictAutoAdvanceDuration: Duration?
  public private(set) var wheelTickHapticCount: Int = 0
  public private(set) var ballotCastHapticCount: Int = 0
  public private(set) var castConfirmPulseCount: Int = 0
  public private(set) var matchCompleteHapticCount: Int = 0

  public var currentLifetimeBestElo: (@MainActor () -> Int?)?
  public var onOnlineMatchFinished: (@MainActor (ClientRatingChange) -> Void)?
  public var onConfirmPartyRemote:
    (
      @MainActor (String, CategoryBaseProfile) async -> Result<
        ClientSwitchPartyResult, ClientHTTPError
      >
    )?
  public var describePartySwitchError: (@MainActor (ClientHTTPError) -> String)?

  public var rules: RuleSet {
    board?.rules ?? defaultRules
  }

  private let defaultRules: RuleSet
  private let driver: any MatchDriving
  private let onlineDriver: (any MatchDriving)?
  private let baseSeed: UInt64
  private let accountKey: String
  private let profileStore: any CandidateProfileStoring
  private let soundPlayer: any SoundPlaying
  private let nowProvider: @MainActor () -> ContinuousClock.Instant
  private let focusGuardDuration: Duration
  private let revealOpeningBeatDuration: Duration
  private let revealVerdictGuardDuration: Duration
  private let revealVerdictAutoAdvanceDuration: Duration
  private let revealClimaxAutoAdvanceDuration: Duration
  private let rematchEscalationFlashDuration: Duration
  private let partyCharterStampDuration: Duration
  private let revealSleep: @Sendable (Duration) async -> Void

  private var matchCounter: UInt64 = 0
  private var wardrobeRandomizeCounter: UInt64 = 0
  private var lastFocusChangedAt: ContinuousClock.Instant?
  private var verdictEnteredAt: ContinuousClock.Instant?
  private var isForfeitingOnlineMatch: Bool = false
  private var didEditLookInCustomizer: Bool = false
  private var didEditStageInCustomizer: Bool = false
  @ObservationIgnored private var hasPendingLookCommit: Bool = false
  @ObservationIgnored private var hasPendingStageCommit: Bool = false
  private var hasPresentedElectionSplashForMatch: Bool = false
  private var hasSeededPassEntitlements: Bool = false
  private var isReduceMotionEnabled: Bool = false
  private var isAssistiveNavigationEnabled: Bool = false
  private var revealBeatTask: Task<Void, Never>?
  private var revealBeatGeneration: UInt64 = 0
  private var rematchFlashTask: Task<Void, Never>?
  private var rematchFlashGeneration: UInt64 = 0
  private var partySwitchTask: Task<Void, Never>?
  private var partySwitchGeneration: UInt64 = 0
  private var debatePlaylistBag: DebatePlaylistShuffleBag

  private var audioController: (any AudioControlling)? {
    soundPlayer as? any AudioControlling
  }

  private var activeDriver: any MatchDriving {
    isOnlineSession ? (onlineDriver ?? driver) : driver
  }

  /// An injected `driver` should share `seed`: rematches are seeded from it, so a `LocalMatchDriver`
  /// built with another seed replays its first match but not its rematches.
  public init(
    rules: RuleSet = .v6Offline,
    seed: UInt64? = nil,
    accountKey: String = ProfileAccountKey.guest,
    profileStore: any CandidateProfileStoring = UserDefaultsCandidateProfileStore(),
    soundPlayer: any SoundPlaying = AudioController(),
    focusGuardDuration: Duration = .milliseconds(250),
    revealOpeningBeatDuration: Duration = .milliseconds(1_050),
    revealVerdictGuardDuration: Duration = .milliseconds(350),
    revealVerdictAutoAdvanceDuration: Duration = .milliseconds(2_800),
    revealClimaxAutoAdvanceDuration: Duration = .milliseconds(3_400),
    rematchEscalationFlashDuration: Duration = .milliseconds(1_250),
    partyCharterStampDuration: Duration = .milliseconds(650),
    revealSleep: @escaping @Sendable (Duration) async -> Void = { duration in
      try? await Task.sleep(for: duration)
    },
    nowProvider: @escaping @MainActor () -> ContinuousClock.Instant = { ContinuousClock.now },
    launchConfiguration: MatchLaunchConfiguration? = nil,
    driver: (any MatchDriving)? = nil,
    onlineDriver: (any MatchDriving)? = nil
  ) {
    self.defaultRules = rules
    self.debugArenaPresetOverride =
      (launchConfiguration?.arenaPreset != nil || launchConfiguration?.curtainTint != nil)
      ? launchConfiguration?.resolvedArenaMetrics
      : nil
    let resolvedSeed =
      launchConfiguration?.initialSeed ?? seed ?? UInt64.random(in: 1...UInt64.max)
    self.baseSeed = resolvedSeed
    self.isShowingTitleSplash = launchConfiguration?.initialStage == nil
    self.debatePlaylistBag = DebatePlaylistShuffleBag(seed: resolvedSeed ^ 0x50A6_71CE)
    self.accountKey = accountKey
    self.profileStore = profileStore
    self.soundPlayer = soundPlayer
    self.focusGuardDuration = focusGuardDuration
    self.revealOpeningBeatDuration = revealOpeningBeatDuration
    self.revealVerdictGuardDuration = revealVerdictGuardDuration
    self.revealVerdictAutoAdvanceDuration = revealVerdictAutoAdvanceDuration
    self.revealClimaxAutoAdvanceDuration = revealClimaxAutoAdvanceDuration
    self.rematchEscalationFlashDuration = rematchEscalationFlashDuration
    self.partyCharterStampDuration = partyCharterStampDuration
    self.revealSleep = revealSleep
    self.nowProvider = nowProvider
    self.isMuted = soundPlayer.isMuted
    self.driver = driver ?? LocalMatchDriver(seed: resolvedSeed)
    self.onlineDriver = onlineDriver

    self.driver.attach { [weak self] update in
      self?.handle(update, isFromOnlineDriver: false)
    }
    self.onlineDriver?.attach { [weak self] update in
      self?.handle(update, isFromOnlineDriver: true)
    }
    loadPersistedProfile()

    #if DEBUG
      if let stage = launchConfiguration?.initialStage {
        applyInitialStage(stage)
      }
      if let chromeId = launchConfiguration?.resolvedChromeIdOverride {
        playerStageLook.chromeId = chromeId
      }
    #endif
  }

  // MARK: - Pure Projections

  public var visibleState: PlayerVisibleMatchState? {
    board?.visibleState
  }

  /// Full two-seat state, which only an offline match has.
  public var matchState: MatchState? {
    // Reading `board` first is what lets SwiftUI observe this: the driver is not observable.
    guard board != nil else { return nil }
    return (driver as? LocalMatchDriver)?.matchState
  }

  /// The final result, or `nil` while the match is still being played.
  private var matchOutcome: VisibleMatchOutcome? {
    if let matchEnding {
      return matchEnding.outcome
    }
    if case .finished(let outcome) = visibleState?.phase {
      return outcome
    }
    return nil
  }

  public var isRevealingTurn: Bool {
    lastResolution != nil
  }

  public var activeRoute: SurrealpolitikRoute {
    if isShowingRoadmap {
      return .roadmap
    }
    switch screen {
    case .home: return .home
    case .quiz, .quizResult: return .quiz
    case .customizer: return .customizer
    case .debate: return isRevealingTurn ? .reveal : .debate
    case .result: return .result
    case .league: return .league
    case .passHub: return .passHub
    case .partyHQ: return .home
    }
  }

  public var currentCategory: TopicCategory {
    if let resolution = lastResolution {
      return resolution.category
    }
    return visibleState?.currentCategory ?? .monetarySurrealism
  }

  public var currentPlayerBase: Ideology {
    if let resolution = lastResolution {
      return resolution.yourBase
    }
    return visibleState?.myBase ?? playerBases.base(for: currentCategory)
  }

  public var currentOpponentBase: Ideology {
    if let resolution = lastResolution {
      return resolution.opponentBase
    }
    return visibleState?.opponentBase ?? .conservative
  }

  public var currentPlayerPartyBase: Ideology? {
    if let resolution = lastResolution {
      return resolution.yourPartyBase
    }
    if let partyBase = visibleState?.myPartyBase {
      return partyBase
    }
    return rules.useDualPartyScoring
      ? activeParty.platformBase(for: currentCategory, playerProfile: playerBases)
      : nil
  }

  public var currentOpponentPartyBase: Ideology? {
    if let resolution = lastResolution {
      return resolution.opponentPartyBase
    }
    return visibleState?.opponentPartyBase
  }

  public var currentAnchor: Ideology {
    visibleState?.myAnchor ?? currentPlayerBase
  }

  public var availableOptions: [Ideology] {
    visibleState?.myAvailableOptions ?? currentAnchor.availableDialOptions
  }

  public var currentPrompt: DebatePrompt {
    if let prompt = lastResolution?.prompt {
      return prompt
    }
    if let prompt = visibleState?.currentPrompt {
      return prompt
    }
    if let prompt = visibleState?.history.last?.prompt {
      return prompt
    }
    return DebatePrompts.all[0]
  }

  /// Compact HUD pill label (`MONETARY · 1/15` for v4, `MONETARY · 1/3` for legacy 9-turn rules).
  public var compactCategoryProgressLabel: String {
    let usesOverallProgress = rules.targetHalfPoints != nil || rules.standardTurns >= 15
    guard let state = visibleState else {
      return usesOverallProgress
        ? "\(currentCategory.shortName.uppercased()) · 1/\(rules.standardTurns)"
        : "\(currentCategory.shortName.uppercased()) · 1/3"
    }
    if let resolution = lastResolution {
      if resolution.isSuddenDeath {
        let sd = resolution.turnIndex - rules.standardTurns + 1
        return "SUDDEN DEATH · \(sd)/\(rules.maxSuddenDeathTurns)"
      }
      if usesOverallProgress {
        return
          "\(resolution.category.shortName.uppercased()) · \(resolution.turnIndex + 1)/\(rules.standardTurns)"
      }
      if let pos = state.schedule.questionPosition(forTurn: resolution.turnIndex) {
        return
          "\(resolution.category.shortName.uppercased()) · \(pos.questionIndex + 1)/\(pos.questionsInBlock)"
      }
    }
    switch state.phase {
    case .awaitingMoves(let turnIndex, let isSuddenDeath):
      if isSuddenDeath {
        let sd = turnIndex - rules.standardTurns + 1
        return "SUDDEN DEATH · \(sd)/\(rules.maxSuddenDeathTurns)"
      }
      if usesOverallProgress {
        return
          "\(state.currentCategory.shortName.uppercased()) · \(turnIndex + 1)/\(rules.standardTurns)"
      }
      if let pos = state.schedule.questionPosition(forTurn: turnIndex) {
        return
          "\(state.currentCategory.shortName.uppercased()) · \(pos.questionIndex + 1)/\(pos.questionsInBlock)"
      }
      return
        "\(state.currentCategory.shortName.uppercased()) · \(turnIndex + 1)/\(rules.standardTurns)"
    case .finished:
      return "FINAL TALLY"
    }
  }

  public var targetScoreLabel: String? {
    if rules.usePollTugOfWar {
      return "POLL"
    }
    guard let target = rules.targetHalfPoints else { return nil }
    return "TO \(HalfPointFormatter.formatScore(target, rules: rules))"
  }

  public var activeSeriesBadge: String? {
    guard let series = rematchSeries ?? board?.series else { return nil }
    switch series.stage {
    case .opening: return nil
    case .doubleDown: return "DOUBLE DOWN · 2×"
    case .realpolitik: return "REALPOLITIK · 3×"
    }
  }

  public var isOpponentComputer: Bool {
    board?.opponentIsComputer ?? matchEnding?.opponentIsComputer ?? false
  }

  public var canOfferRematch: Bool {
    guard !isRematchUnavailable else { return false }
    let nextStage = rematchSeries?.nextAvailableStage ?? incomingRematchOffer?.nextStage.coreStage
    guard nextStage != nil else { return false }
    if isOnlineSession || isOnlineMatch {
      guard !isOpponentComputer,
        rematchWindowDeadline != nil,
        !isRematchWindowExpired(),
        linkStatus == .live
      else {
        return false
      }
      return true
    }
    return (driver as? LocalMatchDriver)?.nextPracticeSeriesState() != nil
  }

  public var rematchButtonTitle: String {
    if didSendRematchOffer && incomingRematchOffer == nil {
      return "Waiting…"
    }
    let nextStage = incomingRematchOffer?.nextStage.coreStage ?? rematchSeries?.nextAvailableStage
    if incomingRematchOffer != nil {
      return nextStage == .realpolitik ? "Accept 3×" : "Accept 2×"
    }
    return nextStage == .realpolitik ? "REALPOLITIK 3×" : "Double Down 2×"
  }

  public func remainingRematchSeconds(at now: ContinuousClock.Instant? = nil) -> Int? {
    guard isOnlineSession || isOnlineMatch, let deadline = rematchWindowDeadline else { return nil }
    let current = now ?? nowProvider()
    let remaining = current.duration(to: deadline)
    if remaining <= .zero { return 0 }
    let comps = remaining.components
    let extra = comps.attoseconds > 0 ? 1 : 0
    return max(0, Int(comps.seconds) + extra)
  }

  public func isRematchWindowExpired(at now: ContinuousClock.Instant? = nil) -> Bool {
    guard isOnlineSession || isOnlineMatch, let deadline = rematchWindowDeadline else {
      return false
    }
    let current = now ?? nowProvider()
    return current >= deadline
  }

  /// Syncs the system Reduce Motion setting so 2-beat reveal choreography collapses cleanly to 0ms.
  public func setReduceMotion(_ enabled: Bool) {
    isReduceMotionEnabled = enabled
    if enabled && isRevealingTurn && revealBeat == .openingSpeaker {
      skipToVerdictBeat()
    }
  }

  /// Syncs VoiceOver / Switch Control status from the view layer so Beat 2 reveal auto-advance
  /// pauses automatically and never cuts screen-reader users off mid-quote.
  public func setAssistiveNavigation(_ enabled: Bool) {
    isAssistiveNavigationEnabled = enabled
    if enabled && isRevealingTurn && revealBeat == .verdict {
      cancelRevealBeatTask()
    }
  }

  /// True while Beat 2 (`.verdict`) has an active auto-advance countdown running.
  public var isVerdictAutoAdvancing: Bool {
    isRevealingTurn && revealBeat == .verdict
      && verdictAutoAdvanceStartedAt != nil && verdictAutoAdvanceDuration != nil
  }

  /// Normalized remaining fraction (`1.0` -> `0.0`) for Beat 2's visual countdown hairline.
  public func verdictAutoAdvanceRemainingFraction(
    at now: ContinuousClock.Instant? = nil
  ) -> Double {
    guard isVerdictAutoAdvancing,
      let startedAt = verdictAutoAdvanceStartedAt,
      let duration = verdictAutoAdvanceDuration,
      duration > .zero
    else { return 0 }
    let elapsed = startedAt.duration(to: now ?? nowProvider())
    let totalSeconds =
      Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
    guard totalSeconds > 0 else { return 0 }
    let elapsedSeconds =
      Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
    return min(1.0, max(0.0, 1.0 - (elapsedSeconds / totalSeconds)))
  }

  /// Active v10 Wave 1 living stage gag (Oak Gavel Slam, EXTRA! Broadsheet Scraps, Heckler Tomato
  /// Splat, or Gilded Mirror Halo) matched to the current Beat 2 verdict moment.
  public var activeRevealStageGag: StageGagKind? {
    guard isRevealingTurn, revealBeat == .verdict, let res = lastResolution else { return nil }
    if isPollSweep(res) { return .pollSweep }
    if res.resolutionKind == .convictionClash { return .convictionClash }
    if res.resolutionKind == .authenticMirror && res.winner != .none { return .authenticMirror }
    if res.yourMoveWasFlipFlop || res.opponentMoveWasFlipFlop { return .flipFlop }
    return nil
  }

  /// Effective score displayed in the live poll HUD and swing bar.
  /// Holds the pre-turn score during Beat 1 so the 50/50 bar visibly swings on Beat 2's rebuttal.
  public var displayYourHalfPoints: Int {
    if isRevealingTurn, let res = lastResolution {
      if revealBeat == .openingSpeaker {
        return max(0, res.yourTotalHalfPoints - res.yourDeltaHalfPoints)
      }
      return max(0, res.yourTotalHalfPoints)
    }
    return max(0, matchEnding?.yourTotalHalfPoints ?? visibleState?.myHalfPoints ?? 0)
  }

  public var displayOpponentHalfPoints: Int {
    if isRevealingTurn, let res = lastResolution {
      if revealBeat == .openingSpeaker {
        return max(0, res.opponentTotalHalfPoints - res.opponentDeltaHalfPoints)
      }
      return max(0, res.opponentTotalHalfPoints)
    }
    return max(0, matchEnding?.opponentTotalHalfPoints ?? visibleState?.opponentHalfPoints ?? 0)
  }

  public var playerScoreText: String {
    HalfPointFormatter.formatScore(displayYourHalfPoints, rules: rules)
  }

  public var opponentScoreText: String {
    HalfPointFormatter.formatScore(displayOpponentHalfPoints, rules: rules)
  }

  /// Dynamic live pose for the player's Rive avatar across Debate, Focus, Reveal, Quiz, and Result.
  public var playerPose: CandidatePose {
    switch screen {
    case .home, .league, .passHub, .partyHQ:
      return .idle
    case .customizer:
      return customizerPreviewPose
    case .quiz:
      if let current = currentQuizQuestion, quizAnswers[current.id] != nil {
        return .speaking
      }
      return .idle
    case .quizResult:
      return .smug
    case .result:
      switch matchOutcome {
      case .youWon: return .dancing
      case .opponentWon: return .defeated
      default: return .deadlock
      }
    case .debate:
      if let res = lastResolution {
        if revealBeat == .openingSpeaker {
          if revealOpeningSpeaker == .you { return .speaking }
          return res.winner == .you ? .smug : .idle
        }
        switch res.winner {
        case .you: return .victorious
        case .opponent: return .defeated
        case .none: return .deadlock
        }
      }
      if let focused = focusedIdeology {
        return focused == currentPlayerBase ? .smug : .speaking
      }
      return .idle
    }
  }

  /// Dynamic live pose for the opponent's Rive avatar during Debate, Reveal, and Result.
  public var opponentPose: CandidatePose {
    switch screen {
    case .result:
      switch matchOutcome {
      case .youWon: return .defeated
      case .opponentWon: return .dancing
      default: return .deadlock
      }
    case .debate:
      if let res = lastResolution {
        if revealBeat == .openingSpeaker {
          if revealOpeningSpeaker == .opponent { return .speaking }
          return res.winner == .opponent ? .smug : .idle
        }
        switch res.winner {
        case .you: return .defeated
        case .opponent: return .victorious
        case .none: return .deadlock
        }
      }
      if let focused = focusedIdeology {
        if rules.useHorseshoeRules {
          switch focused.horseshoeMatchup(against: currentOpponentBase) {
          case .defeats: return .shocked
          case .losesTo: return .smug
          case .clash, .mirror: return .speaking
          }
        }
        return focused.defeats(currentOpponentBase) ? .shocked : .smug
      }
      return .idle
    default:
      return .idle
    }
  }

  public var focusedTransition: DialTransition? {
    guard let focused = focusedIdeology else { return nil }
    return currentAnchor.dialTransition(for: focused)
  }

  public var focusedRebuttal: CandidateRebuttal? {
    guard !isRevealingTurn else { return nil }
    let activeIdeology: Ideology? =
      if let focused = focusedIdeology {
        focused
      } else if isOnlineMatch && isMyPickLockedCurrentTurn {
        visibleState?.myPendingMove
      } else {
        nil
      }
    guard let selected = activeIdeology else { return nil }
    let profile = visibleState?.myBases ?? playerBases
    return DebateResponses.previewResponse(
      prompt: currentPrompt,
      selectedIdeology: selected,
      yourCategoryBase: currentPlayerBase,
      yourOverallAlignment: DebateResponses.overallAlignment(for: profile),
      opponentPublicCategoryBase: currentOpponentBase,
      lastRevealedTurn: visibleState?.history.last,
      turnIndex: currentTurnIndex ?? 0,
      yourPartyBase: currentPlayerPartyBase,
      useDualPartyScoring: rules.useDualPartyScoring
    )
  }

  public var focusedRebuttalLine: String? {
    focusedRebuttal?.line
  }

  public var revealPunchline: RevealPunchline? {
    guard let resolution = lastResolution else { return nil }
    let yourProfile = visibleState?.myBases ?? playerBases
    let oppProfile = visibleState?.opponentBases ?? .uniform(resolution.opponentBase)
    return DebateResponses.revealResponse(
      prompt: resolution.prompt ?? currentPrompt,
      resolution: resolution,
      yourOverallAlignment: DebateResponses.overallAlignment(for: yourProfile),
      opponentOverallAlignment: DebateResponses.overallAlignment(for: oppProfile),
      yourPartyBase: resolution.yourPartyBase ?? visibleState?.myPartyBase,
      opponentPartyBase: resolution.opponentPartyBase ?? visibleState?.opponentPartyBase,
      useDualPartyScoring: rules.useDualPartyScoring
    )
  }

  public var isFocusedFlipFlop: Bool {
    guard rules.allowFlipFlop, let focused = focusedIdeology else { return false }
    return !availableOptions.contains(focused)
  }

  public var legalMoves: [Ideology] {
    rules.allowFlipFlop ? Ideology.allCases : availableOptions
  }

  public var pinwheelCaption: String {
    if isOnlineMatch && isTurnDeadlineExpired() {
      return "Time's up · Waiting for turn result"
    }
    if isOnlineMatch && isMyPickLockedCurrentTurn {
      return "Stance locked · Waiting for rival"
    }
    if let focused = focusedIdeology, isFocusedFlipFlop {
      return "Flip-Flop (-1%) · Teleports wheel to \(focused.displayName)"
    }
    guard let transition = focusedTransition else {
      return rules.allowFlipFlop
        ? "Tap a slice to preview · tap again to cast (shuttered = -1%)"
        : "Tap an open slice to preview · tap again to cast"
    }
    switch transition.direction {
    case .hold:
      return "Holds your 3 open slices next turn"
    case .left, .right:
      let unlocked = transition.unlocked?.displayName ?? ""
      let locked = transition.locked?.displayName ?? ""
      return "Opens \(unlocked) · Shutters \(locked)"
    }
  }

  /// One-time Turn 1 micro-coach placeholder shown inside the reserved speech box until the player
  /// casts their very first ballot; returns `nil` forever afterward so returning players stay clean.
  public var firstTurnCoachPlaceholder: String? {
    guard !hasCompletedFirstTurn,
      !isRevealingTurn,
      !isReconnectingOnline,
      !isMyPickLockedCurrentTurn,
      focusedIdeology == nil
    else { return nil }
    return "Tap any slice to preview speech & matchups · colored rim marks your rival's window."
  }

  /// Stage reveal highlight fed to `RevealSurrealOverlay` on Beat 2 (`.verdict`).
  public var revealHighlight: StageRevealHighlight {
    guard isRevealingTurn, revealBeat == .verdict, let res = lastResolution else {
      return .standard
    }
    if isPollSweep(res) { return .pollSweep }
    if res.resolutionKind == .authenticMirror && res.winner != .none { return .authenticMirror }
    return .standard
  }

  /// Breaking-news "EXTRA!" edition stinger headline shown on dramatic turn milestones that
  /// `RevealSurrealOverlay` does not already banner (Poll Sweep owns its own `"EXTRA! 100% SWEEP"`
  /// ribbon inside `RevealSurrealOverlay` to honor `band-once`).
  public var revealExtraStingerTitle: String? {
    guard isRevealingTurn, revealBeat == .verdict, let res = lastResolution else { return nil }
    if isPollSweep(res) {
      return nil
    }
    if isMathematicalKnockout(res) {
      return res.winner == .you ? "EXTRA! MATHEMATICAL KNOCKOUT" : "EXTRA! FLOOR KNOCKOUT"
    }
    if res.resolutionKind == .convictionClash && res.winner != .none {
      return "CONVICTION CLASH DECIDED"
    }
    return nil
  }

  /// Breaking-news "EXTRA!" edition header shown on Final Tally strictly for milestone endings
  /// (Double Down 2×, REALPOLITIK 3×, 100% Poll Sweep, or Mathematical Knockout).
  public var resultExtraStingerTitle: String? {
    if let series = rematchSeries ?? matchEnding?.series {
      switch series.stage {
      case .realpolitik:
        return "EXTRA! REALPOLITIK 3× FINALE"
      case .doubleDown:
        return "EXTRA! DOUBLE DOWN 2× EDITION"
      case .opening:
        break
      }
    }
    guard rules.usePollTugOfWar,
      matchEnding?.endReason == nil || matchEnding?.endReason == .completed
    else { return nil }
    let yourPts = matchEnding?.yourTotalHalfPoints ?? visibleState?.myHalfPoints ?? 0
    let oppPts = matchEnding?.opponentTotalHalfPoints ?? visibleState?.opponentHalfPoints ?? 0
    let pollCap = max(2, rules.startingPollHalfPoints * 2)
    if yourPts >= pollCap || oppPts >= pollCap {
      return "EXTRA! 100% LANDSLIDE SWEEP"
    }
    let turnsPlayed = visibleState?.history.count ?? rules.standardTurns
    let remaining = rules.standardTurns - turnsPlayed
    if matchOutcome != nil && turnsPlayed > 0 && remaining > 0 {
      let maxComeback = remaining * rules.maxSingleTurnSwingHalfPoints
      let lead = abs(yourPts - rules.startingPollHalfPoints)
      if lead > maxComeback {
        return "EXTRA! MATHEMATICAL KNOCKOUT"
      }
    }
    return nil
  }

  /// Active broadsheet speech clipping rendered on stage for either Beat 1 or Beat 2 of Turn Reveal.
  public var activeRevealSpeechCard: RevealSpeechCard? {
    guard let resolution = lastResolution else { return nil }
    let prompt = resolution.prompt ?? currentPrompt
    let yourProfile = visibleState?.myBases ?? playerBases
    let oppProfile = visibleState?.opponentBases ?? .uniform(resolution.opponentBase)
    let yourOverall = DebateResponses.overallAlignment(for: yourProfile)
    let oppOverall = DebateResponses.overallAlignment(for: oppProfile)

    if revealBeat == .openingSpeaker {
      let speaker = revealOpeningSpeaker
      guard speaker != .none else { return nil }
      let move = speaker == .you ? resolution.yourMove : resolution.opponentMove
      guard let spokenIdeology = move else { return nil }
      let isYou = speaker == .you
      let categoryBase = isYou ? resolution.yourBase : resolution.opponentBase
      let partyBase =
        isYou
        ? (resolution.yourPartyBase ?? visibleState?.myPartyBase)
        : (resolution.opponentPartyBase ?? visibleState?.opponentPartyBase)
      let otherBase = isYou ? resolution.opponentBase : resolution.yourBase
      let rebuttal = DebateResponses.previewResponse(
        prompt: prompt,
        selectedIdeology: spokenIdeology,
        yourCategoryBase: categoryBase,
        yourOverallAlignment: isYou ? yourOverall : oppOverall,
        opponentPublicCategoryBase: otherBase,
        lastRevealedTurn: nil,
        turnIndex: resolution.turnIndex,
        yourPartyBase: partyBase,
        useDualPartyScoring: rules.useDualPartyScoring
      )
      let badges = modifierBadges(for: speaker, in: resolution, includePayoffDeltas: false)
      return RevealSpeechCard(
        speaker: speaker,
        speakerLabel: isYou ? "YOU TAKE THE FLOOR" : "RIVAL TAKES THE FLOOR",
        ideologyName: spokenIdeology.displayName.uppercased(),
        modifierBadges: badges,
        line: rebuttal.line,
        isCounterRebuttal: false,
        isBetrayal: rebuttal.loyaltyTier == .betrayal
      )
    }

    guard let punchline = revealPunchline else { return nil }
    let speaker = resolution.winner
    let spokenIdeology: Ideology? =
      switch speaker {
      case .you: resolution.yourMove
      case .opponent: resolution.opponentMove
      case .none: resolution.yourMove ?? resolution.opponentMove
      }
    let deltaHalf: Int =
      switch speaker {
      case .you: resolution.yourDeltaHalfPoints
      case .opponent: resolution.opponentDeltaHalfPoints
      case .none: 0
      }
    let deltaText = HalfPointFormatter.formatDelta(deltaHalf, rules: rules)
    let speakerLabel: String =
      switch speaker {
      case .you: "YOUR REBUTTAL"
      case .opponent: "RIVAL COUNTERS"
      case .none: "FLOOR DEADLOCK"
      }
    // Authentic Mirror pays a flat +1% regardless of stacked base/party bonuses, so show descriptive
    // conviction tags without numeric payoff deltas that would contradict the +1% score.
    let showNumericDeltas = resolution.resolutionKind != .authenticMirror
    let badges =
      speaker == .none
      ? []
      : modifierBadges(for: speaker, in: resolution, includePayoffDeltas: showNumericDeltas)
    let ruleBadge = verdictRuleBadge(for: resolution)
    return RevealSpeechCard(
      speaker: speaker,
      speakerLabel: speakerLabel,
      ideologyName: spokenIdeology?.displayName.uppercased(),
      modifierBadges: badges,
      verdictRuleBadge: ruleBadge.visible,
      accessibilityRuleSummary: ruleBadge.voiceOver,
      deltaBadge: deltaText,
      line: punchline.line,
      isCounterRebuttal: speaker != .none,
      isBetrayal: punchline.loyaltyTier == .betrayal
    )
  }

  /// Footer headline synced to the active reveal beat (Beat 1 opening vs Beat 2 verdict).
  public var revealBeatFooterTitle: String {
    guard isRevealingTurn, revealBeat == .openingSpeaker else { return revealTitle }
    return revealOpeningSpeaker == .you ? "Your Opening Statement" : "Rival Takes the Mic"
  }

  /// Footer subtitle synced to the active reveal beat.
  public var revealBeatFooterSubtitle: String {
    guard isRevealingTurn, revealBeat == .openingSpeaker else { return revealSubtitle }
    return "Tap stage or Rebut to counter."
  }

  /// Deterministic speaker order for Beat 1: defeated/countered candidate speaks first on decisive
  /// turns so the winner interrupts with the rebuttal; ties split cleanly by `(turnIndex + seed) % 2`.
  public func deterministicOpeningSpeaker(for resolution: VisibleTurnResolution) -> RelativeWinner {
    switch resolution.winner {
    case .you:
      return resolution.opponentMove != nil ? .opponent : .none
    case .opponent:
      return resolution.yourMove != nil ? .you : .none
    case .none:
      guard resolution.yourMove != nil, resolution.opponentMove != nil else { return .none }
      return ((UInt64(resolution.turnIndex) &+ baseSeed) & 1 == 0) ? .you : .opponent
    }
  }

  private func isPollSweep(_ resolution: VisibleTurnResolution) -> Bool {
    guard rules.usePollTugOfWar else { return false }
    let cap = max(2, rules.startingPollHalfPoints * 2)
    return resolution.yourTotalHalfPoints >= cap || resolution.opponentTotalHalfPoints >= cap
  }

  private func isMathematicalKnockout(_ resolution: VisibleTurnResolution) -> Bool {
    guard rules.usePollTugOfWar, !isPollSweep(resolution), !resolution.isSuddenDeath else {
      return false
    }
    let remaining = max(0, rules.standardTurns - (resolution.turnIndex + 1))
    guard remaining > 0 else { return false }
    let maxComeback = remaining * rules.maxSingleTurnSwingHalfPoints
    let lead = abs(resolution.yourTotalHalfPoints - rules.startingPollHalfPoints)
    return lead > maxComeback
  }

  private func modifierBadges(
    for seat: RelativeWinner,
    in resolution: VisibleTurnResolution,
    includePayoffDeltas: Bool
  ) -> [String] {
    let isYou = seat == .you
    guard let move = isYou ? resolution.yourMove : resolution.opponentMove else { return [] }
    let base = isYou ? resolution.yourBase : resolution.opponentBase
    let partyBase =
      isYou
      ? (resolution.yourPartyBase ?? visibleState?.myPartyBase)
      : (resolution.opponentPartyBase ?? visibleState?.opponentPartyBase)
    let wasFlipFlop = isYou ? resolution.yourMoveWasFlipFlop : resolution.opponentMoveWasFlipFlop
    let wasAuto = isYou ? resolution.yourMoveWasAutoPick : resolution.opponentMoveWasAutoPick

    var badges: [String] = []
    if move == base {
      badges.append(includePayoffDeltas ? "BASE +1%" : "PERSONAL BASE")
    } else if rules.useHorseshoeRules && move.mirrorOpposite == base {
      badges.append(includePayoffDeltas ? "CROSSED -1%" : "CROSSED BASE")
    }
    if let partyBase {
      if move == partyBase {
        badges.append(includePayoffDeltas ? "PARTY +1%" : "PARTY LINE")
      } else if rules.useHorseshoeRules && move.mirrorOpposite == partyBase {
        badges.append(includePayoffDeltas ? "OFF-PARTY -1%" : "OFF-PARTY")
      }
    }
    if wasFlipFlop {
      badges.append(includePayoffDeltas ? "FLIP-FLOP -1%" : "FLIP-FLOP")
    }
    if wasAuto {
      badges.append("AUTO")
    }
    return badges
  }

  /// Returns the clipping rule label separated into visible text (`band-once`: nil when the stage
  /// ribbon or EXTRA! banner already prints that exact headline) and VoiceOver summary (kept even
  /// when the visual ribbon is `accessibilityHidden(true)`).
  private func verdictRuleBadge(
    for resolution: VisibleTurnResolution
  ) -> (visible: String?, voiceOver: String?) {
    guard rules.useHorseshoeRules else { return (nil, nil) }
    switch resolution.resolutionKind {
    case .convictionClash:
      if resolution.winner != .none {
        return (nil, "Conviction Clash")
      }
      return ("CONVICTION CLASH", "Conviction Clash")
    case .authenticMirror:
      if resolution.winner != .none {
        return (nil, "Authentic Mirror +1%")
      }
      return ("AUTHENTIC MIRROR +1%", "Authentic Mirror +1%")
    case .deadlock:
      return ("DEADLOCK · 0%", "Deadlock, 0%")
    case .timeout:
      return ("TIME EXPIRED", "Time expired")
    case .standardWin:
      let winnerMove = resolution.winner == .you ? resolution.yourMove : resolution.opponentMove
      let loserMove = resolution.winner == .you ? resolution.opponentMove : resolution.yourMove
      guard let w = winnerMove, let l = loserMove else { return (nil, nil) }
      let label =
        "\(Self.horseshoeTierBadgeLabel(for: w)) > \(Self.horseshoeTierBadgeLabel(for: l))"
      return (label, label)
    }
  }

  private static func horseshoeTierBadgeLabel(for ideology: Ideology) -> String {
    switch ideology.horseshoeTier {
    case .extreme: "EXTREME"
    case .mainstream: "MAINSTREAM"
    case .moderate: "MODERATE"
    }
  }

  /// Dynamic wheel/turn cue shown strictly when a slice is focused, locked, expired, or syncing.
  /// Returns `nil` when idle so static tap instructions live cleanly inside the bottom-right `?` help sheet.
  public var activeWheelCue: String? {
    if isReconnectingOnline {
      return "Picks resume automatically once connected"
    }
    if isOnlineMatch && isTurnDeadlineExpired() {
      return pinwheelCaption
    }
    if isOnlineMatch && isMyPickLockedCurrentTurn {
      return pinwheelCaption
    }
    guard focusedIdeology != nil else { return nil }
    if !hasCompletedFirstTurn {
      return "Tap again to cast · \(pinwheelCaption)"
    }
    return pinwheelCaption
  }

  public var revealTitle: String {
    guard let res = lastResolution else { return "" }
    if rules.useHorseshoeRules {
      switch res.resolutionKind {
      case .convictionClash:
        if res.winner == .you {
          return
            "Conviction Clash! (\(HalfPointFormatter.formatDelta(res.yourDeltaHalfPoints, rules: rules)))"
        }
        if res.winner == .opponent {
          return
            "Rival Wins Clash (\(HalfPointFormatter.formatDelta(res.opponentDeltaHalfPoints, rules: rules)))"
        }
      case .authenticMirror:
        if res.winner == .you {
          return
            "Authentic Voice! (\(HalfPointFormatter.formatDelta(res.yourDeltaHalfPoints, rules: rules)))"
        }
        if res.winner == .opponent {
          return
            "Rival Authentic Voice (\(HalfPointFormatter.formatDelta(res.opponentDeltaHalfPoints, rules: rules)))"
        }
      case .standardWin, .deadlock, .timeout:
        break
      }
    }
    switch res.winner {
    case .you:
      return
        "You Win the Floor! (\(HalfPointFormatter.formatDelta(res.yourDeltaHalfPoints, rules: rules)))"
    case .opponent:
      return
        "Opposition Carries It (\(HalfPointFormatter.formatDelta(res.opponentDeltaHalfPoints, rules: rules)))"
    case .none:
      return rules.usePollTugOfWar
        ? "Tie: Deadlock (0%)"
        : (rules.useDualPartyScoring ? "Tie: Deadlock (0)" : "Tie: Deadlock (0.0)")
    }
  }

  public var revealSubtitle: String {
    guard let res = lastResolution else { return "" }
    if rules.useHorseshoeRules {
      switch res.resolutionKind {
      case .convictionClash:
        return res.winner == .you
          ? "Stronger personal & party conviction won the clash."
          : "Rival's stronger conviction settled the clash."
      case .authenticMirror:
        return res.winner == .you
          ? "Same pick! Your truer alignment broke the mirror for +1%."
          : "Same pick! Rival's truer alignment took +1%."
      case .deadlock:
        if res.yourMove == nil && res.opponentMove == nil {
          return "Both lecterns missed the bell."
        }
        return "Even conviction. Live polls hold steady."
      case .timeout:
        if res.yourMove == nil && res.opponentMove == nil {
          return "Both lecterns missed the bell."
        }
        return res.winner == .you
          ? "Opposition missed the bell."
          : "You missed the bell."
      case .standardWin:
        if res.winner == .you {
          return res.yourMoveWasFlipFlop
            ? "Bold Flip-Flop (-1%) still swung the poll!"
            : "Your Horseshoe counter swung the poll!"
        }
        return res.opponentMoveWasFlipFlop
          ? "Rival's Flip-Flop (-1%) caught your stance."
          : "Opposition countered your stance on the floor."
      }
    }
    if rules.useDualPartyScoring {
      let unalignedWin = HalfPointFormatter.formatCompactWin(rules.unalignedWinHalfPoints)
      let personalWin = HalfPointFormatter.formatCompactWin(
        rules.unalignedWinHalfPoints + rules.personalMatchBonusHalfPoints
      )
      let partyWin = HalfPointFormatter.formatCompactWin(
        rules.unalignedWinHalfPoints + rules.partyMatchBonusHalfPoints
      )
      let stackedWin = HalfPointFormatter.formatCompactWin(
        rules.unalignedWinHalfPoints + rules.personalMatchBonusHalfPoints
          + rules.partyMatchBonusHalfPoints
      )
      switch res.winner {
      case .you:
        if let move = res.yourMove {
          switch DebateResponses.dualAlignment(
            pick: move, categoryBase: res.yourBase, partyBase: res.yourPartyBase)
          {
          case .alignedBoth: return "Personal base and party line stacked for \(stackedWin)!"
          case .personalOnly: return "Your personal stance carried the floor for \(personalWin)."
          case .partyOnly: return "Holding the party line earned \(partyWin)."
          case .crossedBoth:
            return "Outmaneuvered the opposition across the aisle for \(unalignedWin)."
          }
        }
        return "Outmaneuvered the opposition on the floor."
      case .opponent:
        if let move = res.opponentMove {
          switch DebateResponses.dualAlignment(
            pick: move, categoryBase: res.opponentBase, partyBase: res.opponentPartyBase)
          {
          case .alignedBoth: return "Their personal base and party line stacked for \(stackedWin)."
          case .personalOnly: return "Their personal stance carried the floor for \(personalWin)."
          case .partyOnly: return "Their party line earned \(partyWin)."
          case .crossedBoth: return "Regroup on the next rotation."
          }
        }
        return "Regroup on the next rotation."
      case .none:
        if res.yourMove == nil && res.opponentMove == nil {
          return "Both lecterns missed the bell."
        }
        return "Same stance. Neither candidate scores."
      }
    }
    switch res.winner {
    case .you:
      if res.yourMove == res.yourBase {
        return "Your 2× base doubles your victory."
      }
      return "Outmaneuvered the opposition on the floor."
    case .opponent:
      if res.opponentMove == res.opponentBase {
        return "Their 2× base doubled their score."
      }
      return "Regroup on the next rotation."
    case .none:
      if res.yourMove == nil && res.opponentMove == nil {
        return "Both lecterns missed the bell."
      }
      return "Same stance. Neither candidate scores."
    }
  }

  public var advanceButtonTitle: String {
    if matchOutcome != nil {
      return "Results"
    }
    if case .awaitingMoves(_, isSuddenDeath: true) = visibleState?.phase {
      return "Tiebreak"
    }
    return "Next"
  }

  public var isOnlineMatch: Bool {
    board?.isOnline == true
  }

  public var isReconnectingOnline: Bool {
    isOnlineMatch && (linkStatus == .reconnecting || linkStatus == .connecting)
  }

  public var currentTurnIndex: Int? {
    guard case .awaitingMoves(let turnIndex, _) = visibleState?.phase else { return nil }
    return turnIndex
  }

  public var isOpponentLockedCurrentTurn: Bool {
    guard let turnIndex = currentTurnIndex else { return false }
    return opponentLockedTurnIndex == turnIndex
  }

  public var isMyPickLockedCurrentTurn: Bool {
    guard let turnIndex = currentTurnIndex else { return false }
    return lockedTurnIndex == turnIndex
  }

  /// Whole seconds remaining on the active online turn deadline using monotonic integer math.
  public func remainingTurnSeconds(at now: ContinuousClock.Instant? = nil) -> Int? {
    guard isOnlineMatch, let deadline = board?.deadline else { return nil }
    let current = now ?? nowProvider()
    if current < deadline.opensAt {
      return max(0, (deadline.limitMs + 999) / 1_000)
    }
    let remaining = current.duration(to: deadline.closesAt)
    if remaining <= .zero {
      return 0
    }
    let comps = remaining.components
    let extraSecond = comps.attoseconds > 0 ? 1 : 0
    return max(0, Int(comps.seconds) + extraSecond)
  }

  public func isTurnDeadlineExpired(at now: ContinuousClock.Instant? = nil) -> Bool {
    guard isOnlineMatch, let deadline = board?.deadline else { return false }
    let current = now ?? nowProvider()
    return current >= deadline.closesAt
  }

  /// Concise 1920s rubber-stamp headline pressed onto `MatchResultView`'s tally header.
  public var resultStampText: String {
    if let reason = matchEnding?.endReason, reason != .completed {
      return reason == .doubleForfeit ? "DEADLOCK" : "FORFEIT"
    }
    switch matchOutcome {
    case .youWon:
      let yourHalfPoints = matchEnding?.yourTotalHalfPoints ?? visibleState?.myHalfPoints ?? 0
      let oppHalfPoints =
        matchEnding?.opponentTotalHalfPoints ?? visibleState?.opponentHalfPoints ?? 0
      let pollCap = max(2, rules.startingPollHalfPoints * 2)
      if rules.usePollTugOfWar
        && (yourHalfPoints >= pollCap || yourHalfPoints - oppHalfPoints >= 32)
      {
        return "LANDSLIDE!"
      }
      return "ELECTED!"
    case .opponentWon:
      if resultIsSweepOrKO {
        return "ROUTED!"
      }
      return "DEFEATED"
    default:
      return "DEADLOCK"
    }
  }

  /// Number of shuttered-slice Flip-Flop penalties the player incurred during this match.
  public var resultFlipFlopCount: Int {
    visibleState?.history.count(where: \.yourMoveWasFlipFlop) ?? 0
  }

  /// Whether this match was a counted cross-party General Election upset win over a higher-ranked
  /// party (requires positive Party Votes awarded so unrated 24h repeats or ineligible matches do
  /// not fire a phantom Kilofaint Upset).
  public var resultIsUpsetWin: Bool {
    guard matchOutcome == .youWon, let banner = board?.electionBanner,
      banner.context == .generalElection,
      let yourRank = banner.yourPartyRank,
      let oppRank = banner.opponentPartyRank,
      yourRank > oppRank,
      let electionResult = matchEnding?.electionResult,
      electionResult.context == .generalElection,
      electionResult.yourPartyVotesDelta > 0
    else {
      return false
    }
    return true
  }

  /// Whether this finished match concluded by 100% Poll Sweep or early Mathematical Knockout.
  public var resultIsSweepOrKO: Bool {
    guard rules.usePollTugOfWar else { return false }
    if let reason = matchEnding?.endReason, reason != .completed {
      return false
    }
    let yourHalfPoints = matchEnding?.yourTotalHalfPoints ?? visibleState?.myHalfPoints ?? 0
    let oppHalfPoints =
      matchEnding?.opponentTotalHalfPoints ?? visibleState?.opponentHalfPoints ?? 0
    let pollCap = max(2, rules.startingPollHalfPoints * 2)
    let turnsPlayed = visibleState?.history.count ?? 0
    return yourHalfPoints >= pollCap || oppHalfPoints >= pollCap
      || (turnsPlayed > 0 && turnsPlayed < rules.standardTurns)
  }

  /// Deterministic 1-line "TOMORROW'S FRONT PAGE" satire headline for `MatchResultView`.
  public var resultTomorrowsFrontPageHeadline: String {
    PartyChronicleEngine.tomorrowsFrontPageHeadline(
      yourPartyId: matchYourParty.id,
      opponentPartyId: opponentParty?.id,
      didWin: matchOutcome == .youWon,
      isDraw: matchOutcome == .draw,
      isSweepOrKO: resultIsSweepOrKO,
      isUpset: resultIsUpsetWin,
      hadFlipFlop: resultFlipFlopCount > 0,
      stakesMultiplier: (rematchSeries ?? matchEnding?.series)?.stakesMultiplier ?? 1
    )
  }

  /// Event key selecting your Party Boss's reactive post-match telegram on `MatchResultView`.
  public var resultBossQuipEvent: PartyBossQuipEvent {
    let nextStage = rematchSeries?.nextAvailableStage ?? incomingRematchOffer?.nextStage.coreStage
    return PartyChronicleEngine.resultQuipEvent(
      didWin: matchOutcome == .youWon,
      isDraw: matchOutcome == .draw,
      isSweepOrKO: resultIsSweepOrKO,
      isUpset: resultIsUpsetWin,
      hadFlipFlop: resultFlipFlopCount > 0,
      canOfferDoubleDown: canOfferRematch && nextStage == .doubleDown
    )
  }

  public var outcomeTitle: String {
    if let reason = matchEnding?.endReason {
      switch reason {
      case .doubleForfeit:
        return "Double Forfeit Draw"
      case .forfeitQuit, .forfeitMissedTurns:
        switch matchOutcome {
        case .youWon: return "Victory by Forfeit"
        case .opponentWon: return "Forfeit Defeat"
        default: return "Double Forfeit Draw"
        }
      case .completed:
        break
      }
    }
    switch matchOutcome {
    case .youWon:
      let yourHalfPoints = matchEnding?.yourTotalHalfPoints ?? visibleState?.myHalfPoints ?? 0
      let opponentHalfPoints =
        matchEnding?.opponentTotalHalfPoints ?? visibleState?.opponentHalfPoints ?? 0
      let margin = yourHalfPoints - opponentHalfPoints
      if rules.usePollTugOfWar {
        let pollCap = max(2, rules.startingPollHalfPoints * 2)
        let turnsPlayed = visibleState?.history.count ?? rules.standardTurns
        if yourHalfPoints >= pollCap {
          return "100% Landslide Sweep!"
        } else if turnsPlayed < rules.standardTurns {
          return "Debate Winner!"
        } else if margin >= 32 {
          return "Decisive Victory"
        } else {
          return "Narrow Victory"
        }
      }
      if margin >= 8 {
        return "Landslide Victory"
      } else if margin >= 4 {
        return "Decisive Victory"
      } else {
        return "Narrow Victory"
      }
    case .opponentWon:
      if rules.usePollTugOfWar {
        let oppHalfPoints =
          matchEnding?.opponentTotalHalfPoints ?? visibleState?.opponentHalfPoints ?? 0
        let pollCap = max(2, rules.startingPollHalfPoints * 2)
        let turnsPlayed = visibleState?.history.count ?? rules.standardTurns
        if oppHalfPoints >= pollCap {
          return "Opposition Landslide"
        } else if turnsPlayed < rules.standardTurns {
          return "Debate Defeat"
        }
      }
      return "Opposition Wins"
    default: return "Deadlocked Chamber"
    }
  }

  public var outcomeSubtitle: String {
    if let message = matchEnding?.summaryMessage {
      return message
    }
    switch matchOutcome {
    case .youWon:
      let yourHalfPoints = matchEnding?.yourTotalHalfPoints ?? visibleState?.myHalfPoints ?? 0
      let opponentHalfPoints =
        matchEnding?.opponentTotalHalfPoints ?? visibleState?.opponentHalfPoints ?? 0
      let margin = yourHalfPoints - opponentHalfPoints
      if rules.usePollTugOfWar {
        let pollCap = max(2, rules.startingPollHalfPoints * 2)
        let turnsPlayed = visibleState?.history.count ?? rules.standardTurns
        if yourHalfPoints >= pollCap {
          return "Every precinct in the chamber swung your way."
        } else if turnsPlayed < rules.standardTurns {
          return "Mathematical knockout. Your lead cannot be caught."
        } else if margin >= 32 {
          return "A commanding sweep of the live election polls."
        } else {
          return "You edged out your rival by the narrowest margin."
        }
      }
      if margin >= 8 {
        return "The gallery erupts in confetti and top hats."
      } else if margin >= 4 {
        return "A commanding sweep of the debate floor."
      } else {
        return "You edged out your rival by the narrowest margin."
      }
    case .opponentWon:
      return "Your rival claims the chandelier spotlight tonight."
    default:
      return "Even sudden death could not break the tie."
    }
  }

  public func winHalfPoints(for ideology: Ideology) -> Int {
    let isFlipFlop = rules.allowFlipFlop && !currentAnchor.availableDialOptions.contains(ideology)
    return Scoring.halfPointsForWin(
      pick: ideology,
      base: currentPlayerBase,
      partyBase: currentPlayerPartyBase,
      isFlipFlop: isFlipFlop,
      rules: rules
    )
  }

  public func strategyDisplayName(_ strategy: ComputerStrategy) -> String {
    switch strategy {
    case .random: "Wildcard"
    case .loyal: "Loyalist"
    case .optimal: "Balanced"
    case .strategist: "Strategist"
    }
  }

  public func strategySummary(_ strategy: ComputerStrategy) -> String {
    switch strategy {
    case .random: "Unpredictable whims inside its 3-slice window."
    case .loyal: "Clings tightly to its personal and party stances."
    case .optimal: "Mixes Nash-weighted picks inside its 3-slice window."
    case .strategist: "Reads your window and plans ahead for upcoming topics."
    }
  }

  // MARK: - Alignment Quiz Projections

  public var currentQuizQuestion: AlignmentQuizQuestion? {
    guard quizQuestions.indices.contains(quizIndex) else { return nil }
    return quizQuestions[quizIndex]
  }

  public var currentQuizLeaning: Ideology? {
    guard let question = currentQuizQuestion else { return nil }
    let catAnswers =
      quizQuestions
      .filter { $0.category == question.category }
      .compactMap { quizAnswers[$0.id] }
    guard !catAnswers.isEmpty else { return nil }
    return AlignmentQuiz.computeBase(answers: catAnswers)
  }

  public var canAdvanceQuiz: Bool {
    guard let question = currentQuizQuestion else { return false }
    return quizAnswers[question.id] != nil
  }

  public var isLastQuizQuestion: Bool {
    !quizQuestions.isEmpty && quizIndex >= quizQuestions.count - 1
  }

  // MARK: - Navigation & Setup Intents

  public func toggleMute() {
    isMuted.toggle()
    soundPlayer.isMuted = isMuted
    if !isMuted {
      soundPlayer.play(.buttonTick)
    }
  }

  public func selectStrategy(_ strategy: ComputerStrategy) {
    selectedStrategy = strategy
    soundPlayer.play(.buttonTick)
  }

  public func openPracticeSetup() {
    guard screen == .home else { return }
    isShowingPracticeSetup = true
    soundPlayer.play(.paperRustle)
  }

  public func dismissPracticeSetup() {
    guard isShowingPracticeSetup else { return }
    isShowingPracticeSetup = false
    soundPlayer.play(.buttonTick)
  }

  public func openCustomizer() {
    isShowingPracticeSetup = false
    teardownResultSessionIfLeaving()
    customizerPreviewPose = .idle
    customizerPreviewLook = nil
    customizerPreviewStageLook = nil
    didEditLookInCustomizer = false
    didEditStageInCustomizer = false
    hasPendingLookCommit = false
    hasPendingStageCommit = false
    soundPlayer.play(.paperRustle)
    screen = .customizer
  }

  public func closeCustomizer() {
    // Discard any unowned Content Pass try-on preview so saved look & stage stay owned & valid.
    // Only persist slots the player actually modified so opening Wardrobe never overwrites corrupted data.
    customizerPreviewLook = nil
    customizerPreviewStageLook = nil
    if didEditLookInCustomizer {
      persistLook()
    }
    if didEditStageInCustomizer {
      persistStageLook()
    }
    didEditLookInCustomizer = false
    didEditStageInCustomizer = false
    hasPendingLookCommit = false
    hasPendingStageCommit = false
    soundPlayer.play(.paperRustle)
    screen = .home
  }

  /// Flushes any deferred disk persistence from an interactive color/curtain drag when a mixer
  /// closes before its drag-end callback fires.
  public func flushPendingWardrobeEdits() {
    if hasPendingLookCommit {
      hasPendingLookCommit = false
      persistLook()
    }
    if hasPendingStageCommit {
      hasPendingStageCommit = false
      persistStageLook()
    }
  }

  public func openLeague() {
    isShowingPracticeSetup = false
    soundPlayer.play(.paperRustle)
    screen = .league
  }

  public func closeLeague() {
    soundPlayer.play(.paperRustle)
    screen = .home
  }

  public func openPassHub() {
    isShowingPracticeSetup = false
    teardownResultSessionIfLeaving()
    soundPlayer.play(.paperRustle)
    screen = .passHub
  }

  public func closePassHub() {
    soundPlayer.play(.paperRustle)
    screen = .home
  }

  public func openPartyHQ() {
    isShowingPracticeSetup = false
    #if DEBUG
      debugPartyHQTrailingPreview = false
      debugPartyHQBossPoseOverride = nil
    #endif
    teardownResultSessionIfLeaving()
    soundPlayer.play(.paperRustle)
    screen = .partyHQ
  }

  public func closePartyHQ() {
    soundPlayer.play(.paperRustle)
    screen = .home
  }

  public func setCustomizerPreviewPose(_ pose: CandidatePose) {
    customizerPreviewPose = pose
    soundPlayer.play(.wheelClick)
    if pose == .victorious {
      playerWinCount += 1
    } else if pose == .defeated {
      playerLoseCount += 1
    } else if pose == .speaking || pose == .deadlock {
      playerShoutCount += 1
    }
  }

  public func cycleCustomizerPreviewPose() {
    let all = CandidatePose.allCases
    guard let currentIdx = all.firstIndex(of: customizerPreviewPose) else {
      setCustomizerPreviewPose(.idle)
      return
    }
    let nextIdx = (currentIdx + 1) % all.count
    setCustomizerPreviewPose(all[nextIdx])
  }

  /// Selects a Parametric Body Build (`lanky`, `classic`, `stout` — all 3 Free Base forever).
  public func selectBodyBuild(_ build: CandidateBodyBuild) {
    playerLook.bodyBuild = build.rawValue
    didEditLookInCustomizer = true
    if var preview = customizerPreviewLook {
      preview.bodyBuild = build.rawValue
      customizerPreviewLook = preview
    }
    soundPlayer.play(.wheelClick)
    persistLook()
  }

  /// Selects a value for any of the 13 wearable slots or silk color.
  /// Base-free items persist immediately to `playerLook`; Pass items audition live on stage
  /// inside `customizerPreviewLook` without overwriting the player's owned saved look.
  /// Swapping `.head` atomically auto-pairs native `.ears`, `.nose`, and `.mouth` and clears
  /// stale sub-feature tints in a single click & single persistence write, while preserving
  /// explicit cross-species sub-feature edits made afterward.
  public func selectPart(_ value: String, for slot: CandidatePartSlot) {
    let isOwned: Bool =
      if slot == .silkColor {
        AccessoryPalette(rawValue: value) != nil
      } else if let item = CosmeticCatalog.item(slot: slot, id: value) {
        PassProgressEngine.isOwned(unlock: item.unlock, entitlements: passEntitlements)
      } else {
        false
      }

    func applySlotMutation(on look: inout CandidateLook) {
      let didChangeHead = slot == .head && look.head != value
      look.setValue(value, for: slot)
      if didChangeHead {
        for subSlot: CandidatePartSlot in [.ears, .nose, .mouth] {
          let matchedId = CandidateLook.defaultSubFeature(for: subSlot, head: value)
          look.setValue(matchedId, for: subSlot)
          look.setTintRGB(nil, for: subSlot)
          look.setShadingTintRGB(nil, for: subSlot)
        }
      }
    }

    if isOwned {
      applySlotMutation(on: &playerLook)
      // Switching to a different owned wearable in the same slot must never leave an unmastered
      // tint/shading persisted on `playerLook` (which the server would reject with `unownedItem`).
      if slot != .silkColor,
        !ObjectMasteryEngine.isSlotInkMastered(
          slot: slot,
          itemId: value,
          primaryRGB: playerLook.tintRGB(for: slot),
          shadingRGB: playerLook.shadingTintRGB(for: slot),
          headId: playerLook.head,
          headCustomRGB: playerLook.tintRGB(for: .head),
          mastery: itemMastery
        )
      {
        playerLook.setTintRGB(nil, for: slot)
        playerLook.setShadingTintRGB(nil, for: slot)
        wardrobeStatusNotice =
          "\(slot.displayName.uppercased()) INK RESET · NEEDS MASTERY ON NEW PIECE"
      } else {
        wardrobeStatusNotice = nil
      }
      didEditLookInCustomizer = true
      if var preview = customizerPreviewLook {
        applySlotMutation(on: &preview)
        customizerPreviewLook = shouldClearLookPreview(preview) ? nil : preview
      }
      soundPlayer.play(.wheelClick)
      persistLook()
    } else {
      var preview = customizerPreviewLook ?? playerLook
      applySlotMutation(on: &preview)
      customizerPreviewLook = preview
      soundPlayer.play(.wheelClick)
    }
  }

  private func shouldClearLookPreview(_ preview: CandidateLook) -> Bool {
    preview.lockedPassCount(entitlements: passEntitlements) == 0
      && ObjectMasteryEngine.unmasteredInkReasons(
        look: preview, stageLook: .standardBroadsheet, mastery: itemMastery
      ).isEmpty
  }

  /// Sets (or resets with `nil`) a per-element custom color tint clamped through `TintGamut`.
  /// Enforces the 4-tier Printing Press Object Mastery ladder (`0 / 3 / 8 / 15` completed debates):
  /// mastered inks persist to `playerLook`; unmastered inks audition live in `customizerPreviewLook`.
  /// Pass `commit: false` during continuous wheel/slider drags to avoid per-frame audio & disk churn.
  public func selectSlotColor(_ rgb: Int?, for slot: CandidatePartSlot, commit: Bool = true) {
    guard slot != .silkColor else { return }
    let activeLook = customizerPreviewLook ?? playerLook
    let nextShading = rgb == nil ? nil : activeLook.shadingTintRGB(for: slot)
    updateSlotInk(primaryRGB: rgb, shadingRGB: nextShading, for: slot, commit: commit)
  }

  /// Atomically sets primary + optional shading tint for a wearable slot clamped through `TintGamut`.
  /// During interactive drags (`commit: false`), updates live preview/look state in memory only;
  /// on drag release (`commit: true`), plays one tactile tick and persists once.
  public func updateSlotInk(
    primaryRGB: Int?,
    shadingRGB: Int?,
    for slot: CandidatePartSlot,
    commit: Bool = true
  ) {
    guard slot != .silkColor else { return }
    let clampedPrimary = primaryRGB.map { TintGamut.clamp($0) }
    let clampedShading = clampedPrimary == nil ? nil : shadingRGB.map { TintGamut.clamp($0) }
    let activeLook = customizerPreviewLook ?? playerLook
    let isMastered = ObjectMasteryEngine.isSlotInkMastered(
      slot: slot,
      itemId: activeLook.value(for: slot),
      primaryRGB: clampedPrimary,
      shadingRGB: clampedShading,
      headId: activeLook.head,
      headCustomRGB: slot == .head ? clampedPrimary : activeLook.tintRGB(for: .head),
      mastery: itemMastery
    )
    if isMastered {
      playerLook.setTintRGB(clampedPrimary, for: slot)
      playerLook.setShadingTintRGB(clampedShading, for: slot)
      didEditLookInCustomizer = true
      if var preview = customizerPreviewLook {
        preview.setTintRGB(clampedPrimary, for: slot)
        preview.setShadingTintRGB(clampedShading, for: slot)
        customizerPreviewLook = shouldClearLookPreview(preview) ? nil : preview
      }
      if commit {
        hasPendingLookCommit = false
        soundPlayer.play(.buttonTick)
        persistLook()
      } else {
        hasPendingLookCommit = true
      }
    } else {
      var preview = customizerPreviewLook ?? playerLook
      preview.setTintRGB(clampedPrimary, for: slot)
      preview.setShadingTintRGB(clampedShading, for: slot)
      customizerPreviewLook = preview
      if commit {
        soundPlayer.play(.buttonTick)
      }
    }
  }

  /// Sets primary + optional shading color atomically (used by the 3 Artist Default palette presets).
  /// Enforces Printing Press Object Mastery (`0 / 3 / 8` debates); unmastered varieties preview live.
  public func selectSlotPalette(_ preset: CosmeticColorPreset, for slot: CandidatePartSlot) {
    guard slot != .silkColor else { return }
    let clampedPrimary = preset.primaryRGB.map { TintGamut.clamp($0) }
    let clampedShading = preset.shadingRGB.map { TintGamut.clamp($0) }
    let activeLook = customizerPreviewLook ?? playerLook
    let isMastered = ObjectMasteryEngine.isSlotInkMastered(
      slot: slot,
      itemId: activeLook.value(for: slot),
      primaryRGB: clampedPrimary,
      shadingRGB: clampedShading,
      headId: activeLook.head,
      headCustomRGB: slot == .head ? clampedPrimary : activeLook.tintRGB(for: .head),
      mastery: itemMastery
    )
    if isMastered {
      playerLook.setTintRGB(clampedPrimary, for: slot)
      playerLook.setShadingTintRGB(clampedShading, for: slot)
      didEditLookInCustomizer = true
      hasPendingLookCommit = false
      if var preview = customizerPreviewLook {
        preview.setTintRGB(clampedPrimary, for: slot)
        preview.setShadingTintRGB(clampedShading, for: slot)
        customizerPreviewLook = shouldClearLookPreview(preview) ? nil : preview
      }
      soundPlayer.play(.buttonTick)
      persistLook()
    } else {
      var preview = customizerPreviewLook ?? playerLook
      preview.setTintRGB(clampedPrimary, for: slot)
      preview.setShadingTintRGB(clampedShading, for: slot)
      customizerPreviewLook = preview
      soundPlayer.play(.buttonTick)
    }
  }

  /// Sets (or clears to Auto-Match with `nil`) the custom shading/trim tint for a wearable slot.
  /// Enforces Printing Press Object Mastery (`15` debates for custom shading); unmastered shading previews live.
  /// Pass `commit: false` during continuous slider drags to avoid per-frame audio & disk churn.
  public func selectSlotShadingColor(
    _ rgb: Int?,
    for slot: CandidatePartSlot,
    commit: Bool = true
  ) {
    guard slot != .silkColor else { return }
    let clamped = rgb.map { TintGamut.clamp($0) }
    let activeLook = customizerPreviewLook ?? playerLook
    let isMastered = ObjectMasteryEngine.isSlotInkMastered(
      slot: slot,
      itemId: activeLook.value(for: slot),
      primaryRGB: activeLook.tintRGB(for: slot),
      shadingRGB: clamped,
      headId: activeLook.head,
      headCustomRGB: activeLook.tintRGB(for: .head),
      mastery: itemMastery
    )
    if isMastered {
      playerLook.setShadingTintRGB(clamped, for: slot)
      didEditLookInCustomizer = true
      if var preview = customizerPreviewLook {
        preview.setShadingTintRGB(clamped, for: slot)
        customizerPreviewLook = shouldClearLookPreview(preview) ? nil : preview
      }
      if commit {
        hasPendingLookCommit = false
        soundPlayer.play(.buttonTick)
        persistLook()
      } else {
        hasPendingLookCommit = true
      }
    } else {
      var preview = customizerPreviewLook ?? playerLook
      preview.setShadingTintRGB(clamped, for: slot)
      customizerPreviewLook = preview
      if commit {
        soundPlayer.play(.buttonTick)
      }
    }
  }

  /// Applies a 1-tap free Archetype Preset (Human Mayor, Donkey Firebrand, Bear Industrialist, etc.).
  public func applyArchetypePreset(_ preset: CandidateArchetypePreset) {
    var nextLook = preset.look
    nextLook.emotes = playerLook.emotes
    playerLook = nextLook
    customizerPreviewLook = nil
    didEditLookInCustomizer = true
    soundPlayer.play(.paperRustle)
    persistLook()
  }

  /// Generates a chaotic, 100%-owned surrealist candidate mix without triggering locked Pass previews.
  public func randomizeUnhingedLook() {
    wardrobeRandomizeCounter &+= 1
    var localRNG = SeededRandomNumberGenerator(
      seed: baseSeed &+ wardrobeRandomizeCounter &* 0x9E37_79B9_7F4A_7C15
    )
    var nextLook = CandidateLook.unhingedRandom(
      entitlements: passEntitlements,
      mastery: itemMastery,
      using: &localRNG
    )
    nextLook.emotes = playerLook.emotes
    playerLook = nextLook
    customizerPreviewLook = nil
    wardrobeStatusNotice = nil
    didEditLookInCustomizer = true
    soundPlayer.play(.paperRustle)
    persistLook()
  }

  /// Clears ONLY unmastered custom inks on the player's saved look and stage so pre-Mastery saved
  /// builds can enter online queues in 1 tap without losing mastered inks or equipped parts.
  public func resetSavedUnmasteredInks() {
    var didChangeLook = false
    for slot in CandidatePartSlot.allCases where slot != .silkColor {
      let itemId = playerLook.value(for: slot)
      if !ObjectMasteryEngine.isSlotInkMastered(
        slot: slot,
        itemId: itemId,
        primaryRGB: playerLook.tintRGB(for: slot),
        shadingRGB: playerLook.shadingTintRGB(for: slot),
        headId: playerLook.head,
        headCustomRGB: playerLook.tintRGB(for: .head),
        mastery: itemMastery
      ) {
        playerLook.setTintRGB(nil, for: slot)
        playerLook.setShadingTintRGB(nil, for: slot)
        didChangeLook = true
      }
    }
    var didChangeStage = false
    if !ObjectMasteryEngine.isStageCurtainInkMastered(
      stageLook: playerStageLook, mastery: itemMastery)
    {
      playerStageLook.curtainColor = nil
      didChangeStage = true
    }
    if didChangeLook {
      didEditLookInCustomizer = true
      persistLook()
    }
    if didChangeStage {
      didEditStageInCustomizer = true
      persistStageLook()
    }
    wardrobeStatusNotice = nil
    soundPlayer.play(.paperRustle)
  }

  /// Resets every wearable element back to the artist's original hand-painted colors.
  public func clearAllSlotColors() {
    playerLook.clearAllCustomColors()
    didEditLookInCustomizer = true
    if var preview = customizerPreviewLook {
      preview.clearAllCustomColors()
      customizerPreviewLook = preview
    }
    soundPlayer.play(.paperRustle)
    persistLook()
  }

  /// Selects a Celebration, Reaction, or Dance animation and previews it immediately on stage.
  public func selectEmote(_ emoteId: String, for slot: CandidateEmoteSlot) {
    let previewPose: CandidatePose =
      switch slot {
      case .celebration: .victorious
      case .reaction: .shocked
      case .dance: .dancing
      }
    let isOwned =
      CosmeticCatalog.emote(slot: slot, id: emoteId).map {
        PassProgressEngine.isOwned(unlock: $0.unlock, entitlements: passEntitlements)
      } ?? false
    if isOwned {
      playerLook.setEmoteValue(emoteId, for: slot)
      didEditLookInCustomizer = true
      if var preview = customizerPreviewLook {
        preview.setEmoteValue(emoteId, for: slot)
        customizerPreviewLook = shouldClearLookPreview(preview) ? nil : preview
      }
      persistLook()
    } else {
      var preview = customizerPreviewLook ?? playerLook
      preview.setEmoteValue(emoteId, for: slot)
      customizerPreviewLook = preview
    }
    setCustomizerPreviewPose(previewPose)
  }

  /// Selects any of the 5 modular Stage & UI/UX slots (Theater, Podium, Lighting, Chrome, Pinwheel).
  /// Owned parts persist to `playerStageLook`; unowned Season Pass parts preview live in Wardrobe.
  public func selectStagePart(_ id: String, for slot: StagePartSlot) {
    let unlock: CosmeticUnlock? =
      switch slot {
      case .theme: StageCatalog.theme(id: id)?.unlock
      case .podium: StageCatalog.podium(id: id)?.unlock
      case .lighting: StageCatalog.lighting(id: id)?.unlock
      case .chrome: StageCatalog.chrome(id: id)?.unlock
      case .pinwheel: StageCatalog.pinwheel(id: id)?.unlock
      }
    let isOwned =
      unlock.map { PassProgressEngine.isOwned(unlock: $0, entitlements: passEntitlements) }
      ?? StageCatalog.isFreeBase(slot: slot, id: id)

    if isOwned {
      playerStageLook.setValue(id, for: slot)
      // Switching `.theme` to an unmastered stage must never leave a stale custom `curtainColor`
      // persisted on `playerStageLook` (which the server would reject with `unownedItem`).
      if slot == .theme,
        !ObjectMasteryEngine.isStageCurtainInkMastered(
          stageLook: playerStageLook, mastery: itemMastery)
      {
        playerStageLook.curtainColor = nil
        wardrobeStatusNotice =
          "CURTAIN INK RESET · NEEDS \(ObjectMasteryEngine.stageCurtainInkDebatesRequired)D ON NEW STAGE"
      } else {
        wardrobeStatusNotice = nil
      }
      didEditStageInCustomizer = true
      if var preview = customizerPreviewStageLook {
        preview.setValue(id, for: slot)
        let stillLocked =
          !preview.lockedStageUnlocks(entitlements: passEntitlements).isEmpty
          || !ObjectMasteryEngine.isStageCurtainInkMastered(
            stageLook: preview, mastery: itemMastery)
        customizerPreviewStageLook = stillLocked ? preview : nil
      }
      soundPlayer.play(.wheelClick)
      persistStageLook()
    } else {
      var preview = customizerPreviewStageLook ?? playerStageLook
      preview.setValue(id, for: slot)
      customizerPreviewStageLook = preview
      soundPlayer.play(.wheelClick)
    }
  }

  /// Applies a full 5-slot Stage & UI/UX set preset in one tap. If every slot in the set is
  /// owned, persists all 5 slots cleanly; if any slot is locked, previews the full set without
  /// overwriting saved slots so tapping Revert restores the player's prior stage intact.
  /// Pass `commit: false` during continuous curtain-ink slider drags to defer audio & disk writes.
  public func applyStagePreset(_ preset: StagePreset, commit: Bool = true) {
    var anyLocked = false

    for slot in StagePartSlot.allCases {
      let id = preset.look.value(for: slot)
      let unlock: CosmeticUnlock? =
        switch slot {
        case .theme: StageCatalog.theme(id: id)?.unlock
        case .podium: StageCatalog.podium(id: id)?.unlock
        case .lighting: StageCatalog.lighting(id: id)?.unlock
        case .chrome: StageCatalog.chrome(id: id)?.unlock
        case .pinwheel: StageCatalog.pinwheel(id: id)?.unlock
        }
      let isOwned =
        unlock.map { PassProgressEngine.isOwned(unlock: $0, entitlements: passEntitlements) }
        ?? StageCatalog.isFreeBase(slot: slot, id: id)
      if !isOwned {
        anyLocked = true
        break
      }
    }

    if !ObjectMasteryEngine.isStageCurtainInkMastered(
      stageLook: preset.look, mastery: itemMastery)
    {
      anyLocked = true
    }

    if anyLocked {
      customizerPreviewStageLook = preset.look
    } else {
      let didChange = preset.look != playerStageLook
      if didChange {
        playerStageLook = preset.look
        didEditStageInCustomizer = true
      }
      if commit {
        if didChange || hasPendingStageCommit {
          hasPendingStageCommit = false
          persistStageLook()
        }
      } else if didChange {
        hasPendingStageCommit = true
      }
      customizerPreviewStageLook = nil
    }
    if commit {
      soundPlayer.play(.confirmChime)
    }
  }

  public func openResultPassInfo() {
    guard screen == .result, latestPassReward != nil, activeResultOverlay == nil else { return }
    activeResultOverlay = .passInfo
    soundPlayer.play(.paperRustle)
  }

  public func openResultRematchHint() {
    guard screen == .result, activeResultOverlay == nil else { return }
    activeResultOverlay = .rematchHint
    soundPlayer.play(.paperRustle)
  }

  public func dismissResultOverlay() {
    guard activeResultOverlay != nil else { return }
    activeResultOverlay = nil
    soundPlayer.play(.buttonTick)
  }

  public func updateItemMastery(_ mastery: [String: Int]) {
    itemMastery = mastery
  }

  public func updatePassEntitlements(_ entitlements: [String: PassEntitlement]) {
    if entitlements.isEmpty {
      hasSeededPassEntitlements = false
      passEntitlements = entitlements
      return
    }
    let season = PassCatalog.season1
    if hasSeededPassEntitlements,
      screen == .result || matchEnding != nil,
      let updated = entitlements[season.id]
    {
      let priorPoints = passEntitlements[season.id]?.earnedPoints ?? 0
      if updated.earnedPoints > priorPoints {
        latestPassReward = Self.makePassRewardSummary(
          previousPoints: priorPoints,
          newPoints: updated.earnedPoints,
          ownsPass: updated.ownsPass,
          season: season
        )
      } else if let existing = latestPassReward,
        existing.seasonId == season.id,
        existing.ownsPass != updated.ownsPass
      {
        latestPassReward = PassMatchRewardSummary(
          seasonId: existing.seasonId,
          seasonTitle: existing.seasonTitle,
          seasonSubtitle: existing.seasonSubtitle,
          previousPoints: existing.previousPoints,
          newPoints: existing.newPoints,
          previousLevel: existing.previousLevel,
          newLevel: existing.newLevel,
          maxLevel: existing.maxLevel,
          levelThresholds: existing.levelThresholds,
          unlockedTitles: existing.unlockedTitles,
          nextLevelUnlockTitles: existing.nextLevelUnlockTitles,
          ownsPass: updated.ownsPass,
          currentLevelFloorPoints: existing.currentLevelFloorPoints,
          nextLevelThresholdPoints: existing.nextLevelThresholdPoints
        )
      }
    }
    hasSeededPassEntitlements = true
    passEntitlements = entitlements
  }

  /// Derives a deterministic `PassMatchRewardSummary` from `GameCore` `PassCatalog`,
  /// `CosmeticCatalog`, and `StageCatalog` whenever a match awards Pass points.
  public static func makePassRewardSummary(
    previousPoints: Int,
    newPoints: Int,
    ownsPass: Bool,
    season: PassSeasonDefinition = PassCatalog.season1
  ) -> PassMatchRewardSummary {
    let prevLevel = PassProgressEngine.reachedLevel(forPoints: previousPoints, in: season)
    let newLevel = PassProgressEngine.reachedLevel(forPoints: newPoints, in: season)
    let unlockedTitles: [String] =
      newLevel > prevLevel
      ? unlockTitles(forLevels: (prevLevel + 1)...newLevel, in: season)
      : []
    let nextLevelUnlockTitles: [String] =
      newLevel < season.maxLevel
      ? unlockTitles(forLevels: (newLevel + 1)...(newLevel + 1), in: season)
      : []
    let floorPoints =
      newLevel > 0 && newLevel <= season.levelThresholds.count
      ? season.levelThresholds[newLevel - 1]
      : 0
    let nextThreshold =
      newLevel < season.levelThresholds.count ? season.levelThresholds[newLevel] : nil
    return PassMatchRewardSummary(
      seasonId: season.id,
      seasonTitle: season.title,
      seasonSubtitle: season.subtitle,
      previousPoints: previousPoints,
      newPoints: newPoints,
      previousLevel: prevLevel,
      newLevel: newLevel,
      maxLevel: season.maxLevel,
      levelThresholds: season.levelThresholds,
      unlockedTitles: unlockedTitles,
      nextLevelUnlockTitles: nextLevelUnlockTitles,
      ownsPass: ownsPass,
      currentLevelFloorPoints: floorPoints,
      nextLevelThresholdPoints: nextThreshold
    )
  }

  private static func unlockTitles(
    forLevels range: ClosedRange<Int>,
    in season: PassSeasonDefinition
  ) -> [String] {
    var titles: [String] = []
    for item in CosmeticCatalog.allItems {
      if item.unlock.seasonId == season.id, let lv = item.unlock.level, range.contains(lv) {
        titles.append(item.displayName)
      }
    }
    for emote in CosmeticCatalog.allEmotes {
      if emote.unlock.seasonId == season.id, let lv = emote.unlock.level, range.contains(lv) {
        titles.append(emote.displayName)
      }
    }
    for theme in StageCatalog.allThemes {
      if theme.unlock.seasonId == season.id, let lv = theme.unlock.level, range.contains(lv) {
        titles.append(theme.displayName)
      }
    }
    for podium in StageCatalog.allPodiums {
      if podium.unlock.seasonId == season.id, let lv = podium.unlock.level, range.contains(lv) {
        titles.append(podium.displayName)
      }
    }
    for lighting in StageCatalog.allLighting {
      if lighting.unlock.seasonId == season.id, let lv = lighting.unlock.level, range.contains(lv) {
        titles.append(lighting.displayName)
      }
    }
    for sign in StageCatalog.allSignStyles {
      if sign.unlock.seasonId == season.id, let lv = sign.unlock.level, range.contains(lv) {
        titles.append(sign.displayName)
      }
    }
    for chrome in StageCatalog.allChromes {
      if chrome.unlock.seasonId == season.id, let lv = chrome.unlock.level, range.contains(lv) {
        titles.append(chrome.displayName)
      }
    }
    for pinwheel in StageCatalog.allPinwheels {
      if pinwheel.unlock.seasonId == season.id, let lv = pinwheel.unlock.level, range.contains(lv) {
        titles.append(pinwheel.displayName)
      }
    }
    return titles
  }

  /// Dismisses the non-blocking Rematch Escalation Front-Page Extra Masthead early.
  public func dismissRematchEscalationFlash() {
    rematchFlashGeneration &+= 1
    rematchFlashTask?.cancel()
    rematchFlashTask = nil
    rematchEscalationKicker = nil
    rematchEscalationTitle = nil
    rematchEscalationSubtitle = nil
    isRematchEscalationRealpolitik = false
  }

  public func selectSilkColor(_ color: String) {
    selectPart(color, for: .silkColor)
  }

  public func revertLockedWardrobePreview() {
    customizerPreviewLook = nil
    customizerPreviewStageLook = nil
    if customizerPreviewPose == .dancing {
      customizerPreviewPose = .idle
    }
    soundPlayer.play(.paperRustle)
  }

  public func dismissError() {
    gameplayErrorMessage = nil
    partySelectionError = nil
    lookPersistenceError = nil
    stagePersistenceError = nil
    profilePersistenceError = nil
  }

  public func openAlignmentQuiz(questionsPerCategory: Int = 3) {
    isShowingPracticeSetup = false
    cancelPendingPartySwitch()
    // 21 satirical dilemmas (3 per political arena across all 7 categories) with blind shuffled choices.
    var questions: [AlignmentQuizQuestion] = []
    for category in TopicCategory.allCases {
      questions.append(
        contentsOf: AlignmentQuiz.questions(for: category, count: questionsPerCategory))
    }
    quizQuestions = questions
    quizIndex = 0
    quizAnswers = [:]
    latestQuizEvaluation = nil
    selectedPartyIdInReveal = nil
    partySelectionError = nil
    soundPlayer.play(.paperRustle)
    screen = .quiz
  }

  public func dismissTitleSplash(playSound: Bool = true) {
    guard isShowingTitleSplash else { return }
    isShowingTitleSplash = false
    if playSound {
      soundPlayer.play(.paperRustle)
    }
    activateLobbyMusicIfNeeded()
  }

  public func activateLobbyMusicIfNeeded() {
    guard let audio = audioController else { return }
    guard audio.activeMusicTrack == nil else { return }
    switch screen {
    case .debate:
      let track = activeDebateTrack ?? drawNextDebateTrack()
      audio.setMusic(track, forceRestart: false)
    case .result:
      audio.setMusic(MusicTrack.gameOverTrack, forceRestart: true)
    case .home, .quiz, .quizResult, .customizer, .league, .passHub, .partyHQ:
      audio.setMusic(
        isSearchingOnline ? MusicTrack.queueTrack : MusicTrack.menuTrack, forceRestart: false)
    }
  }

  private func drawNextDebateTrack() -> MusicTrack {
    let next = debatePlaylistBag.next()
    activeDebateTrack = next
    return next
  }

  private func setLobbyMusic() {
    activeDebateTrack = nil
    audioController?.setMusic(MusicTrack.menuTrack, forceRestart: false)
  }

  private func restoreNonQueueMusic() {
    if screen == .result {
      audioController?.setMusic(MusicTrack.gameOverTrack, forceRestart: false)
    } else {
      setLobbyMusic()
    }
  }

  public func selectQuizAnswer(_ ideology: Ideology) {
    guard let question = currentQuizQuestion else { return }
    quizAnswers[question.id] = ideology
    soundPlayer.play(.wheelClick)
    audioController?.playScaleDegree(BellPitchMapping.selectionDegree(for: ideology), octave: 3)
    wheelTickHapticCount += 1
    playerShoutCount += 1
  }

  public func advanceQuiz() {
    guard canAdvanceQuiz else { return }
    if isLastQuizQuestion {
      var grouped: [TopicCategory: [Ideology]] = [:]
      for q in quizQuestions {
        if let ans = quizAnswers[q.id] {
          grouped[q.category, default: []].append(ans)
        }
      }
      let evaluation = PoliticalPartyCatalog.evaluateQuiz(
        answersByCategory: grouped,
        defaultBase: .moderate
      )
      latestQuizEvaluation = evaluation
      selectedPartyIdInReveal = evaluation.recommendedParty.id
      soundPlayer.play(.confirmChime)
      screen = .quizResult
    } else {
      quizIndex += 1
      soundPlayer.play(.paperRustle)
    }
  }

  public func selectPartyInReveal(_ partyId: String) {
    guard let eval = latestQuizEvaluation,
      eval.qualifiedParties.contains(where: { $0.id == partyId })
    else {
      return
    }
    selectedPartyIdInReveal = partyId
    wheelTickHapticCount += 1
    soundPlayer.play(.wheelClick)
  }

  public func dismissElectionSplash() {
    isShowingElectionSplash = false
    soundPlayer.play(.buttonTick)
  }

  private func cancelPendingPartySwitch() {
    partySwitchGeneration &+= 1
    partySwitchTask?.cancel()
    partySwitchTask = nil
    isSubmittingPartySelection = false
    admittedPartyCharterId = nil
  }

  public func confirmPartySelectionAndFinishQuiz(withCharterStamp: Bool = false) {
    guard !isSubmittingPartySelection && admittedPartyCharterId == nil else { return }
    guard let eval = latestQuizEvaluation else {
      screen = .home
      return
    }
    let chosenId = PoliticalPartyCatalog.resolve(
      partyId: selectedPartyIdInReveal,
      for: eval.profile
    ).id

    func completeAdmission() {
      self.playerBases = eval.profile
      self.playerPartyId = chosenId
      self.hasCompletedQuiz = true
      self.persistBaseProfile()
      self.profileStore.savePartyId(chosenId, accountKey: self.accountKey)
      self.soundPlayer.play(.victoryFanfare)
      self.audioController?.playScaleSequence(
        BellPitchMapping.correctResultPhrase, stepDuration: .milliseconds(80))

      if withCharterStamp && !self.isReduceMotionEnabled && self.partyCharterStampDuration > .zero {
        self.partySwitchGeneration &+= 1
        let stampGen = self.partySwitchGeneration
        let dwell = self.partyCharterStampDuration
        let sleep = self.revealSleep
        self.admittedPartyCharterId = chosenId
        self.partySwitchTask = Task { [weak self] in
          await sleep(dwell)
          guard !Task.isCancelled, let self, self.partySwitchGeneration == stampGen else { return }
          guard self.screen == .quizResult else { return }
          self.admittedPartyCharterId = nil
          self.screen = .home
        }
      } else {
        self.admittedPartyCharterId = nil
        self.screen = .home
      }
    }

    if let onConfirmPartyRemote {
      guard !isSubmittingPartySelection && admittedPartyCharterId == nil else { return }
      partySwitchGeneration &+= 1
      let generation = partySwitchGeneration
      partySwitchTask?.cancel()
      isSubmittingPartySelection = true
      partySelectionError = nil
      partySwitchTask = Task { [weak self] in
        guard let self else { return }
        let result = await onConfirmPartyRemote(chosenId, eval.profile)
        guard !Task.isCancelled, self.partySwitchGeneration == generation else { return }
        self.isSubmittingPartySelection = false
        guard self.screen == .quizResult else { return }
        switch result {
        case .success:
          completeAdmission()
        case .failure(let error):
          if case .missingSessionToken = error {
            completeAdmission()
          } else {
            self.partySelectionError =
              self.describePartySwitchError?(error)
              ?? "Could not update your political party right now."
            self.soundPlayer.play(.errorNotice)
          }
        }
      }
      return
    }

    guard admittedPartyCharterId == nil else { return }
    completeAdmission()
  }

  public func retakeQuizFromReveal() {
    guard !isSubmittingPartySelection else { return }
    openAlignmentQuiz()
  }

  public func previousQuizQuestion() {
    if quizIndex > 0 {
      quizIndex -= 1
      soundPlayer.play(.paperRustle)
    } else {
      exitQuizToHome()
    }
  }

  public func exitQuizToHome() {
    cancelPendingPartySwitch()
    soundPlayer.play(.paperRustle)
    screen = .home
  }

  public func openRoadmap() {
    guard board != nil else { return }
    isShowingRivalReportCard = false
    isShowingHelpSheet = false
    isShowingRoadmap = true
    soundPlayer.play(.paperRustle)
  }

  public func closeRoadmap() {
    isShowingRoadmap = false
    soundPlayer.play(.buttonTick)
  }

  public func openHelpSheet() {
    guard board != nil else { return }
    isShowingRivalReportCard = false
    isShowingRoadmap = false
    isShowingHelpSheet = true
    soundPlayer.play(.paperRustle)
  }

  public func closeHelpSheet() {
    isShowingHelpSheet = false
    soundPlayer.play(.buttonTick)
  }

  public func toggleRivalReportCard() {
    guard isOnlineMatch, !isOpponentComputer, board?.opponentReportCard != nil else { return }
    isShowingRivalReportCard.toggle()
    soundPlayer.play(.buttonTick)
  }

  public func dismissRivalReportCard() {
    guard isShowingRivalReportCard else { return }
    isShowingRivalReportCard = false
  }

  // MARK: - Match Intents

  public func startMatch(playSound: Bool = true, assistiveTimer: Bool = false) {
    isShowingPracticeSetup = false
    isOnlineSession = false
    onlineDriver?.leave()
    isSearchingOnline = false
    isShowingForfeitConfirm = false
    isForfeitingOnlineMatch = false
    connectionStoppedNotice = nil
    hasPresentedElectionSplashForMatch = false
    isShowingElectionSplash = false
    activeResultOverlay = nil
    latestPassReward = nil
    dismissRematchEscalationFlash()
    clearRematchState()
    let matchRules: RuleSet =
      (assistiveTimer && defaultRules.targetHalfPoints != nil)
      ? (defaultRules.useHorseshoeRules
        ? .v6PracticeAccessible
        : (defaultRules.useDualPartyScoring ? .v5PracticeAccessible : .v4PracticeAccessible))
      : defaultRules
    beginMatch(seed: nil, rulesOverride: matchRules)
    if playSound {
      soundPlayer.play(.paperRustle)
    }
  }

  public func acceptOnlineComputerMatch(difficulty: ComputerMatchDifficulty) {
    guard isSearchingOnline, let online = onlineDriver as? OnlineMatchDriver else { return }
    soundPlayer.play(.confirmChime)
    online.acceptComputerMatch(difficulty: difficulty)
  }

  public func requestRematch() {
    guard canOfferRematch else { return }
    activeResultOverlay = nil
    if isOnlineSession || isOnlineMatch {
      guard let online = onlineDriver as? OnlineMatchDriver else { return }
      if incomingRematchOffer != nil {
        soundPlayer.play(.confirmChime)
        online.acceptRematch()
      } else if !didSendRematchOffer {
        didSendRematchOffer = true
        rematchStatusNotice = "Offer sent · Waiting for rival…"
        soundPlayer.play(.confirmChime)
        online.offerRematch()
      }
      return
    }

    guard let localDriver = driver as? LocalMatchDriver,
      let nextSeries = localDriver.nextPracticeSeriesState()
    else { return }
    clearRematchState()
    matchCounter &+= 1
    localDriver.begin(
      MatchRequest(
        playerBases: playerBases,
        playerPartyId: activeParty.id,
        playerLook: playerLook,
        playerStageLook: playerStageLook,
        opponentStrategy: selectedStrategy,
        rules: board?.rules ?? defaultRules,
        seed: Self.matchSeed(from: baseSeed, matchIndex: matchCounter),
        series: nextSeries
      )
    )
    soundPlayer.play(.victoryFanfare)
  }

  public func startOnlineMatch() {
    isShowingPracticeSetup = false
    guard let onlineDriver else {
      gameplayErrorMessage = "Online play is not configured in this build."
      return
    }
    isOnlineSession = true
    isSearchingOnline = true
    isShowingForfeitConfirm = false
    isForfeitingOnlineMatch = false
    connectionStoppedNotice = nil
    gameplayErrorMessage = nil
    hasPresentedElectionSplashForMatch = false
    isShowingElectionSplash = false
    queueProgress = QueueProgress(waitedMs: 0, ratingBracket: 100)
    soundPlayer.play(.paperRustle)
    audioController?.setMusic(MusicTrack.queueTrack, forceRestart: false)
    onlineDriver.begin(
      MatchRequest(
        playerBases: playerBases,
        playerPartyId: activeParty.id,
        playerLook: playerLook,
        playerStageLook: playerStageLook,
        opponentStrategy: selectedStrategy,
        rules: defaultRules,
        seed: nil
      )
    )
  }

  public func cancelOnlineQueue() {
    isSearchingOnline = false
    isOnlineSession = false
    queueProgress = nil
    if let online = onlineDriver as? OnlineMatchDriver {
      online.leaveQueue()
    } else {
      onlineDriver?.leave()
    }
    soundPlayer.play(.buttonTick)
    restoreNonQueueMusic()
  }

  public func openForfeitConfirmation() {
    guard isOnlineMatch else { return }
    isShowingHelpSheet = false
    isShowingRoadmap = false
    isShowingRivalReportCard = false
    isShowingForfeitConfirm = true
    soundPlayer.play(.buttonTick)
  }

  public func dismissForfeitConfirmation() {
    isShowingForfeitConfirm = false
    soundPlayer.play(.buttonTick)
  }

  public func confirmForfeitMatch() {
    isShowingForfeitConfirm = false
    if let online = onlineDriver as? OnlineMatchDriver {
      if linkStatus == .live {
        isForfeitingOnlineMatch = true
        online.quitMatch()
      } else {
        isOnlineSession = false
        isForfeitingOnlineMatch = false
        online.leave()
        isSearchingOnline = false
        connectionStoppedNotice = nil
        board = nil
        clearMatchProgress()
        hasPresentedElectionSplashForMatch = false
        isShowingElectionSplash = false
        isShowingRoadmap = false
        gameplayErrorMessage = "Left the debate while offline."
        screen = .home
        setLobbyMusic()
      }
    } else {
      activeDriver.leave()
      returnToHome()
    }
  }

  public func exitStoppedOnlineMatchToHome() {
    connectionStoppedNotice = nil
    returnToHome()
  }

  public func retryStoppedOnlineMatch() {
    guard connectionStoppedNotice?.canRetry == true else { return }
    connectionStoppedNotice = nil
    gameplayErrorMessage = nil
    reconnectToActiveOnlineMatch()
  }

  public func reconnectToActiveOnlineMatch() {
    let isPlayingOfflinePractice =
      !isOnlineSession && board != nil && !isOnlineMatch && (screen == .debate || screen == .result)
    guard !isPlayingOfflinePractice else { return }
    guard let online = onlineDriver as? OnlineMatchDriver else { return }
    isOnlineSession = true
    isSearchingOnline = false
    connectionStoppedNotice = nil
    hasPresentedElectionSplashForMatch = false
    isShowingElectionSplash = false
    online.reconnectToActiveMatch()
  }

  public func handleAppBackground() {
    (soundPlayer as? any AudioControlling)?.handleAppBackground()
    guard isOnlineSession, let online = onlineDriver as? OnlineMatchDriver else { return }
    online.handleAppBackground()
  }

  public func handleAppForeground() {
    (soundPlayer as? any AudioControlling)?.handleAppForeground()
    guard isOnlineSession, let online = onlineDriver as? OnlineMatchDriver else { return }
    online.handleAppForeground()
  }

  public func handleOnlineSessionTerminated() {
    cancelPendingPartySwitch()
    isOnlineSession = false
    onlineDriver?.leave()
    isSearchingOnline = false
    isShowingForfeitConfirm = false
    isForfeitingOnlineMatch = false
    connectionStoppedNotice = nil
    board = nil
    clearMatchProgress()
    hasPresentedElectionSplashForMatch = false
    isShowingElectionSplash = false
    isShowingPracticeSetup = false
    isShowingRoadmap = false
    screen = .home
    setLobbyMusic()
  }

  private func beginMatch(seed: UInt64?, rulesOverride: RuleSet? = nil) {
    driver.begin(
      MatchRequest(
        playerBases: playerBases,
        playerPartyId: activeParty.id,
        playerLook: playerLook,
        playerStageLook: playerStageLook,
        opponentStrategy: selectedStrategy,
        rules: rulesOverride ?? defaultRules,
        seed: seed
      )
    )
  }

  /// Exits an offline Practice match immediately back to Home so players are never stuck mid-game.
  public func leavePracticeMatch() {
    guard !isOnlineMatch else {
      openForfeitConfirmation()
      return
    }
    driver.leave()
    clearMatchProgress()
    clearRematchState()
    board = nil
    isShowingRoadmap = false
    soundPlayer.play(.paperRustle)
    screen = .home
    setLobbyMusic()
  }

  /// Option 1 Neutral-Idle + 2-Tap Pinwheel Interaction:
  /// - Tapping an unfocused legal slice previews its matchups & next-turn rotation (with 250ms guard).
  /// - Tapping the already-focused slice (once the 250ms guard elapses) immediately casts it!
  public func tapPinwheelSlice(_ ideology: Ideology) {
    if isShowingElectionSplash {
      isShowingElectionSplash = false
    }
    guard !isRevealingTurn else { return }
    guard legalMoves.contains(ideology) else {
      soundPlayer.play(.buttonTick)
      return
    }

    let now = nowProvider()
    if focusedIdeology == ideology {
      castFocusedIdeology()
    } else {
      focusedIdeology = ideology
      lastFocusChangedAt = now
      gameplayErrorMessage = nil
      wheelTickHapticCount += 1
      soundPlayer.play(.wheelClick)
      audioController?.playScaleDegree(BellPitchMapping.selectionDegree(for: ideology), octave: 3)
    }
  }

  public func clearFocus() {
    guard !isRevealingTurn, focusedIdeology != nil else { return }
    focusedIdeology = nil
    lastFocusChangedAt = nil
  }

  /// Explicit cast (used by tapping the solid `CAST +N` pill or second tap on focused slice).
  /// Always enforces `focusGuardDuration` so an accidental rapid double-tap cannot cast.
  public func castFocusedIdeology() {
    guard let pick = focusedIdeology else { return }
    let now = nowProvider()
    if let changedAt = lastFocusChangedAt, changedAt.duration(to: now) < focusGuardDuration {
      return
    }
    castBallot(pick)
  }

  public func castBallot(_ ideology: Ideology) {
    guard let state = visibleState, !isRevealingTurn else { return }
    if isOnlineMatch
      && (isReconnectingOnline || isTurnDeadlineExpired() || isMyPickLockedCurrentTurn)
    {
      return
    }
    if !hasCompletedFirstTurn {
      hasCompletedFirstTurn = true
      profileStore.saveHasCompletedFirstTurn(true, accountKey: accountKey)
    }
    isShowingRivalReportCard = false
    castConfirmPulseCount += 1
    soundPlayer.play(.ballotStamp)
    let turnIndex =
      switch state.phase {
      case .awaitingMoves(let turnIndex, _): turnIndex
      case .finished: state.history.count
      }
    activeDriver.submit(turnIndex: turnIndex, ideology: ideology)
    if isOnlineMatch && !isRevealingTurn {
      audioController?.playScaleDegree(1, octave: 4)
    }
  }

  /// Immediately advances Beat 1 (`.openingSpeaker`) into Beat 2 (`.verdict`) so fast players
  /// can skip the opening dwell without delaying their turn.
  public func skipToVerdictBeat() {
    guard isRevealingTurn, revealBeat == .openingSpeaker, let resolution = lastResolution else {
      return
    }
    cancelRevealBeatTask()
    enterVerdictBeat(for: resolution, followedOpeningBeat: true)
  }

  public func advanceAfterReveal() {
    guard isRevealingTurn else { return }
    if revealBeat == .verdict,
      let enteredAt = verdictEnteredAt,
      enteredAt.duration(to: nowProvider()) < revealVerdictGuardDuration
    {
      return
    }
    completeRevealAndAdvance()
  }

  private func completeRevealAndAdvance() {
    guard isRevealingTurn else { return }
    cancelRevealBeatTask()
    lastResolution = nil
    revealBeat = .verdict
    revealOpeningSpeaker = .none
    verdictEnteredAt = nil
    focusedIdeology = nil
    lastFocusChangedAt = nil

    if matchOutcome != nil {
      presentResult()
    } else {
      soundPlayer.play(.paperRustle)
    }
  }

  private func presentResult() {
    cancelRevealBeatTask()
    matchCompleteHapticCount += 1
    // Play the celebratory level-up style intro from 0:00 on every Game Over / Final Tally
    audioController?.setMusic(MusicTrack.gameOverTrack, forceRestart: true)
    switch matchOutcome {
    case .youWon:
      soundPlayer.play(.victoryFanfare)
      audioController?.playScaleSequence(
        BellPitchMapping.correctResultPhrase, stepDuration: .milliseconds(85))
    case .opponentWon:
      soundPlayer.play(.defeatThud)
      audioController?.playScaleSequence(
        BellPitchMapping.incorrectResultPhrase, stepDuration: .milliseconds(105))
    default:
      soundPlayer.play(.deadlockBell)
      audioController?.playScaleSequence(
        BellPitchMapping.deadlockResultPhrase, stepDuration: .milliseconds(90))
    }
    screen = .result
  }

  public func playAgain() {
    activeResultOverlay = nil
    latestPassReward = nil
    dismissRematchEscalationFlash()
    if isOnlineSession || isOnlineMatch {
      clearRematchState()
      startOnlineMatch()
      return
    }
    clearRematchState()
    matchCounter &+= 1
    beginMatch(seed: Self.matchSeed(from: baseSeed, matchIndex: matchCounter))
    soundPlayer.play(.paperRustle)
  }

  public func returnToHome() {
    if isOnlineSession && rematchWindowDeadline != nil && !isRematchUnavailable,
      let online = onlineDriver as? OnlineMatchDriver
    {
      online.declineRematch()
    }
    let driverToLeave = activeDriver
    isOnlineSession = false
    driverToLeave.leave()
    isSearchingOnline = false
    isShowingForfeitConfirm = false
    isForfeitingOnlineMatch = false
    connectionStoppedNotice = nil
    board = nil
    clearMatchProgress()
    clearRematchState()
    hasPresentedElectionSplashForMatch = false
    isShowingElectionSplash = false
    isShowingPracticeSetup = false
    isShowingRoadmap = false
    gameplayErrorMessage = nil
    soundPlayer.play(.paperRustle)
    screen = .home
    setLobbyMusic()
  }

  // MARK: - Driver Updates

  private func handle(_ update: MatchUpdate, isFromOnlineDriver: Bool) {
    guard isFromOnlineDriver == isOnlineSession else { return }

    switch update {
    case .searching(let progress):
      queueProgress = progress
      if isOnlineSession {
        isSearchingOnline = true
        audioController?.setMusic(MusicTrack.queueTrack, forceRestart: false)
      }

    case .started(let newBoard):
      isSearchingOnline = false
      isShowingForfeitConfirm = false
      isForfeitingOnlineMatch = false
      connectionStoppedNotice = nil
      clearMatchProgress()
      clearRematchState()
      isOpponentConnected = true
      rematchSeries = newBoard.series
      replaceBoard(with: newBoard)
      isShowingRoadmap = false
      electionSplashAutoDismissDuration = .seconds(4.5)
      let shouldShowSplash =
        newBoard.isOnline && newBoard.electionBanner != nil && newBoard.visibleState.history.isEmpty
      hasPresentedElectionSplashForMatch = shouldShowSplash
      isShowingElectionSplash = shouldShowSplash
      if !shouldShowSplash, let stage = newBoard.series?.stage,
        stage == .doubleDown || stage == .realpolitik,
        newBoard.visibleState.history.isEmpty
      {
        triggerRematchEscalationFlash(for: stage)
      }
      let track = drawNextDebateTrack()
      audioController?.setMusic(track, forceRestart: true)
      screen = .debate
      if (newBoard.series?.gameNumber ?? 1) > 1 {
        soundPlayer.play(.victoryFanfare)
      }

    case .synced(let newBoard):
      isSearchingOnline = false
      isForfeitingOnlineMatch = false
      connectionStoppedNotice = nil
      clearMatchProgress()
      if newBoard.series != nil {
        rematchSeries = newBoard.series
      }
      replaceBoard(with: newBoard)
      electionSplashAutoDismissDuration = .seconds(4.5)
      if newBoard.isOnline && newBoard.electionBanner != nil
        && !hasPresentedElectionSplashForMatch && newBoard.visibleState.history.isEmpty
      {
        hasPresentedElectionSplashForMatch = true
        isShowingElectionSplash = true
      } else if !newBoard.visibleState.history.isEmpty || newBoard.electionBanner == nil {
        isShowingElectionSplash = false
      }
      let syncTrack = activeDebateTrack ?? drawNextDebateTrack()
      audioController?.setMusic(syncTrack, forceRestart: false)
      screen = .debate

    case .moveLocked(let turnIndex):
      lockedTurnIndex = turnIndex

    case .opponentLocked(let turnIndex):
      opponentLockedTurnIndex = turnIndex
      announce("Opponent locked in their stance.")

    case .opponentPresence(let isConnected):
      let changed = isOpponentConnected != isConnected
      isOpponentConnected = isConnected
      if changed {
        announce(isConnected ? "Opponent reconnected." : "Opponent disconnected.")
      }

    case .resolved(let resolution, let newBoard):
      isShowingElectionSplash = false
      replaceBoard(with: newBoard)
      reveal(resolution)

    case .finished(let ending):
      isSearchingOnline = false
      isShowingForfeitConfirm = false
      isForfeitingOnlineMatch = false
      isShowingElectionSplash = false
      hasPresentedElectionSplashForMatch = false
      connectionStoppedNotice = nil
      let previousBest =
        ending.previousLifetimeBestElo
        ?? (isFromOnlineDriver ? currentLifetimeBestElo?() : nil)
      matchEnding = MatchEnding(
        outcome: ending.outcome,
        endReason: ending.endReason,
        yourTotalHalfPoints: ending.yourTotalHalfPoints,
        opponentTotalHalfPoints: ending.opponentTotalHalfPoints,
        summaryMessage: ending.summaryMessage,
        yourRating: ending.yourRating,
        previousLifetimeBestElo: previousBest,
        series: ending.series,
        rematchWindowMs: ending.rematchWindowMs,
        opponentIsComputer: ending.opponentIsComputer,
        electionResult: ending.electionResult
      )
      rematchSeries = ending.series ?? rematchSeries
      if let windowMs = ending.rematchWindowMs, windowMs > 0 {
        rematchWindowDeadline = nowProvider() + .milliseconds(windowMs)
        isRematchUnavailable = false
      } else {
        rematchWindowDeadline = nil
      }
      if isFromOnlineDriver, let ratingChange = ending.yourRating {
        onOnlineMatchFinished?(ratingChange)
      }
      if let reason = ending.endReason, reason != .completed {
        announce("\(outcomeTitle). \(outcomeSubtitle)")
      }
      // A reveal on screen keeps its moment; `advanceAfterReveal()` then shows the result.
      if !isRevealingTurn {
        focusedIdeology = nil
        lastFocusChangedAt = nil
        isShowingRoadmap = false
        isShowingHelpSheet = false
        presentResult()
      }

    case .rematchOffer(let offer):
      if offer.offeredByOpponent {
        incomingRematchOffer = offer
        rematchWindowDeadline = nowProvider() + .milliseconds(max(0, offer.expiresInMs))
        isRematchUnavailable = false
        let stageTitle =
          offer.nextStage == .realpolitik ? "REALPOLITIK 3×" : "Double Down 2×"
        rematchStatusNotice = "Rival challenged you to \(stageTitle)!"
        soundPlayer.play(.confirmChime)
        announce("Rival offered \(stageTitle) rematch.")
      } else {
        didSendRematchOffer = true
        rematchWindowDeadline = nowProvider() + .milliseconds(max(0, offer.expiresInMs))
      }

    case .rematchUnavailable(let reason):
      isRematchUnavailable = true
      incomingRematchOffer = nil
      didSendRematchOffer = false
      rematchWindowDeadline = nil
      switch reason {
      case .opponentLeft:
        rematchStatusNotice = "Rival left the chamber."
      case .opponentDeclined:
        rematchStatusNotice = "Rival declined the rematch."
      case .expired:
        rematchStatusNotice = "Rematch window closed."
      case .notEligible, .rateLimited, .unknown:
        rematchStatusNotice = "Rematch unavailable."
      }

    case .rejected(let problem):
      if problem == .alreadyInMatch {
        // The server follows `alreadyInMatch` with a `matchSnapshot` on the same socket; keep the
        // connection open so the player rejoins cleanly.
        isSearchingOnline = false
        queueProgress = nil
        return
      }
      let message = describe(problem)
      if isForfeitingOnlineMatch, case .transportError = problem {
        isOnlineSession = false
        isForfeitingOnlineMatch = false
        onlineDriver?.leave()
        connectionStoppedNotice = nil
        board = nil
        clearMatchProgress()
        isShowingRoadmap = false
        gameplayErrorMessage = message
        screen = .home
        setLobbyMusic()
      } else if isSearchingOnline {
        isSearchingOnline = false
        isOnlineSession = false
        queueProgress = nil
        onlineDriver?.leave()
        gameplayErrorMessage = message
        restoreNonQueueMusic()
      } else {
        gameplayErrorMessage = message
      }

    case .link(let status):
      let previous = linkStatus
      linkStatus = status
      if status == .reconnecting && previous != .reconnecting {
        announce("Reconnecting. Picks paused.")
      } else if status == .live && previous == .reconnecting {
        announce("Connection restored.")
      }
      if status == .idle {
        if isSearchingOnline {
          isSearchingOnline = false
          isOnlineSession = false
          queueProgress = nil
          restoreNonQueueMusic()
        }
        if isForfeitingOnlineMatch {
          isForfeitingOnlineMatch = false
          isOnlineSession = false
          connectionStoppedNotice = nil
          board = nil
          clearMatchProgress()
          isShowingRoadmap = false
          gameplayErrorMessage = "Left the online debate."
          screen = .home
          setLobbyMusic()
        }
        if screen == .result || matchEnding != nil {
          closeRematchWindowOnDisconnect()
        }
      }
      if case .stopped(let reason) = status {
        let wasSearching = isSearchingOnline
        isSearchingOnline = false
        queueProgress = nil
        if screen == .result || matchEnding != nil {
          closeRematchWindowOnDisconnect()
        }
        if isOnlineMatch && screen == .debate {
          let canRetry = reason != OnlineMatchDriver.matchAbandonedMessage
          isShowingHelpSheet = false
          isShowingRoadmap = false
          isShowingRivalReportCard = false
          connectionStoppedNotice = ConnectionStoppedNotice(message: reason, canRetry: canRetry)
        } else {
          gameplayErrorMessage = reason
          if wasSearching {
            restoreNonQueueMusic()
          }
        }
      }
    }
  }

  private func announce(_ message: String) {
    accessibilityAnnouncementText = message
    accessibilityAnnouncementCount += 1
  }

  private func replaceBoard(with newBoard: MatchBoard) {
    board = newBoard
    opponentLook = newBoard.opponentLook
    let state = newBoard.visibleState
    if case .awaitingMoves(let turnIndex, _) = state.phase {
      lockedTurnIndex = state.myPendingMove == nil ? nil : turnIndex
      opponentLockedTurnIndex = state.opponentHasSubmitted ? turnIndex : nil
    } else {
      lockedTurnIndex = nil
      opponentLockedTurnIndex = nil
    }
  }

  private func cancelRevealBeatTask() {
    revealBeatGeneration &+= 1
    revealBeatTask?.cancel()
    revealBeatTask = nil
    verdictAutoAdvanceStartedAt = nil
    verdictAutoAdvanceDuration = nil
  }

  private func triggerRematchEscalationFlash(for stage: RematchStage) {
    dismissRematchEscalationFlash()
    switch stage {
    case .doubleDown:
      rematchEscalationKicker = "EXTRA! DOUBLE DOWN"
      rematchEscalationTitle = "2× STAKES REMATCH"
      rematchEscalationSubtitle = "Fresh arenas. Double the rating & campaign stakes."
      isRematchEscalationRealpolitik = false
    case .realpolitik:
      rematchEscalationKicker = "SPECIAL EDITION · 1–1 DECIDER"
      rematchEscalationTitle = "REALPOLITIK 3×"
      rematchEscalationSubtitle = "Winner takes the entire Best-of-3 series."
      isRematchEscalationRealpolitik = true
    case .opening:
      return
    }
    guard rematchEscalationFlashDuration > .zero else { return }
    let generation = rematchFlashGeneration
    let dwell = rematchEscalationFlashDuration
    let sleep = revealSleep
    rematchFlashTask = Task { [weak self] in
      await sleep(dwell)
      guard !Task.isCancelled, let self, self.rematchFlashGeneration == generation else { return }
      self.dismissRematchEscalationFlash()
    }
  }

  private func teardownResultSessionIfLeaving() {
    activeResultOverlay = nil
    guard screen == .result else { return }
    if isOnlineSession && rematchWindowDeadline != nil && !isRematchUnavailable,
      let online = onlineDriver as? OnlineMatchDriver
    {
      online.declineRematch()
    }
    let driverToLeave = activeDriver
    isOnlineSession = false
    driverToLeave.leave()
    isSearchingOnline = false
    isShowingForfeitConfirm = false
    isForfeitingOnlineMatch = false
    connectionStoppedNotice = nil
    board = nil
    clearMatchProgress()
    clearRematchState()
    hasPresentedElectionSplashForMatch = false
    isShowingElectionSplash = false
    isShowingPracticeSetup = false
    isShowingRoadmap = false
    gameplayErrorMessage = nil
    setLobbyMusic()
  }

  private func clearMatchProgress() {
    cancelRevealBeatTask()
    dismissRematchEscalationFlash()
    activeResultOverlay = nil
    matchEnding = nil
    latestPassReward = nil
    lastResolution = nil
    revealBeat = .verdict
    revealOpeningSpeaker = .none
    verdictEnteredAt = nil
    focusedIdeology = nil
    lastFocusChangedAt = nil
    gameplayErrorMessage = nil
    queueProgress = nil
    lockedTurnIndex = nil
    opponentLockedTurnIndex = nil
    isShowingRivalReportCard = false
    isShowingHelpSheet = false
  }

  private func clearRematchState() {
    rematchSeries = nil
    rematchWindowDeadline = nil
    incomingRematchOffer = nil
    didSendRematchOffer = false
    rematchStatusNotice = nil
    isRematchUnavailable = false
  }

  private func closeRematchWindowOnDisconnect() {
    let hadOpenWindow =
      rematchWindowDeadline != nil || incomingRematchOffer != nil || didSendRematchOffer
    rematchWindowDeadline = nil
    incomingRematchOffer = nil
    didSendRematchOffer = false
    isRematchUnavailable = true
    if activeResultOverlay == .rematchHint {
      activeResultOverlay = nil
    }
    if hadOpenWindow {
      rematchStatusNotice = "Rematch window closed."
    }
  }

  private func reveal(_ resolution: VisibleTurnResolution) {
    cancelRevealBeatTask()
    dismissRematchEscalationFlash()
    lastResolution = resolution
    verdictEnteredAt = nil
    focusedIdeology = nil
    lastFocusChangedAt = nil
    gameplayErrorMessage = nil
    isShowingRivalReportCard = false
    isShowingHelpSheet = false
    ballotCastHapticCount += 1

    let openingSpeaker = deterministicOpeningSpeaker(for: resolution)
    revealOpeningSpeaker = openingSpeaker
    let shouldPlayOpeningBeat =
      openingSpeaker != .none && !isReduceMotionEnabled && revealOpeningBeatDuration > .zero

    if shouldPlayOpeningBeat {
      revealBeat = .openingSpeaker
      if openingSpeaker == .you {
        playerShoutCount += 1
      } else if openingSpeaker == .opponent {
        opponentShoutCount += 1
      }
      let generation = revealBeatGeneration
      let dwell = revealOpeningBeatDuration
      let sleep = revealSleep
      revealBeatTask = Task { [weak self] in
        await sleep(dwell)
        guard !Task.isCancelled, let self, self.revealBeatGeneration == generation else { return }
        guard self.isRevealingTurn, self.revealBeat == .openingSpeaker,
          let current = self.lastResolution
        else { return }
        self.enterVerdictBeat(for: current, followedOpeningBeat: true)
      }
    } else {
      enterVerdictBeat(for: resolution, followedOpeningBeat: false)
    }
  }

  private func resolvedVerdictAutoAdvanceDuration(
    for resolution: VisibleTurnResolution
  ) -> Duration? {
    guard !isAssistiveNavigationEnabled else { return nil }
    let isDramatic =
      isPollSweep(resolution) || isMathematicalKnockout(resolution)
      || resolution.resolutionKind == .convictionClash
      || (resolution.resolutionKind == .authenticMirror && resolution.winner != .none)
      || matchOutcome != nil
    let baseDuration =
      isDramatic ? revealClimaxAutoAdvanceDuration : revealVerdictAutoAdvanceDuration
    guard baseDuration > .zero else { return nil }

    // Online play syncs Beat 2 auto-advance to the server's `deadline.opensAt` reveal buffer
    // for the upcoming turn so stale deadlines never distort dwell or steal shot-clock time.
    if isOnlineMatch,
      matchOutcome == nil,
      let deadline = board?.deadline,
      deadline.turnIndex == resolution.turnIndex + 1
    {
      let now = nowProvider()
      let untilOpen = now.duration(to: deadline.opensAt)
      let minReadable = max(revealVerdictGuardDuration, .milliseconds(500))
      if untilOpen > .zero {
        return min(baseDuration, max(minReadable, untilOpen))
      }
      return min(baseDuration, max(minReadable, .milliseconds(1_800)))
    }
    return baseDuration
  }

  private func enterVerdictBeat(
    for resolution: VisibleTurnResolution,
    followedOpeningBeat: Bool
  ) {
    cancelRevealBeatTask()
    revealBeat = .verdict
    // Guard accidental taps meant for Beat 1's REBUT button when Beat 2 arrives on the same slot.
    verdictEnteredAt = followedOpeningBeat ? nowProvider() : nil

    if resolution.yourMoveWasFlipFlop {
      playerFlipFlopCount += 1
    }
    if resolution.opponentMoveWasFlipFlop {
      opponentFlipFlopCount += 1
    }
    if resolution.resolutionKind == .convictionClash {
      playerClashCount += 1
      opponentClashCount += 1
    }

    let sweep = isPollSweep(resolution)
    switch resolution.winner {
    case .you:
      playerWinCount += 1
      opponentLoseCount += 1
      if resolution.resolutionKind == .authenticMirror {
        playerAuthenticMirrorCount += 1
      }
      if sweep {
        playerPollSweepCount += 1
      }
      soundPlayer.play(.victoryFanfare)
      audioController?.playScaleSequence(
        BellPitchMapping.correctResultPhrase, stepDuration: .milliseconds(80))
    case .opponent:
      playerLoseCount += 1
      opponentWinCount += 1
      if resolution.resolutionKind == .authenticMirror {
        opponentAuthenticMirrorCount += 1
      }
      if sweep {
        opponentPollSweepCount += 1
      }
      soundPlayer.play(.defeatThud)
      audioController?.playScaleSequence(
        BellPitchMapping.incorrectResultPhrase, stepDuration: .milliseconds(100))
    case .none:
      playerShoutCount += 1
      opponentShoutCount += 1
      soundPlayer.play(.deadlockBell)
      audioController?.playScaleSequence(
        BellPitchMapping.deadlockResultPhrase, stepDuration: .milliseconds(90))
    }

    if activeRevealStageGag != nil {
      stageGagTriggerCount += 1
    }

    announce("\(revealTitle). \(revealSubtitle)")

    if let autoDwell = resolvedVerdictAutoAdvanceDuration(for: resolution) {
      verdictAutoAdvanceStartedAt = nowProvider()
      verdictAutoAdvanceDuration = autoDwell
      let generation = revealBeatGeneration
      let sleep = revealSleep
      revealBeatTask = Task { [weak self] in
        await sleep(autoDwell)
        guard !Task.isCancelled, let self, self.revealBeatGeneration == generation else { return }
        guard self.isRevealingTurn, self.revealBeat == .verdict else { return }
        self.completeRevealAndAdvance()
      }
    }
  }

  // MARK: - Persistence

  private func loadPersistedProfile() {
    do {
      if let savedLook = try profileStore.loadLook(accountKey: accountKey) {
        // Preserve invalid looks so AvatarView surfaces its visible "UNKNOWN PART" fallback
        // instead of silently replacing the saved candidate.
        playerLook = savedLook
        if !savedLook.isValid {
          lookPersistenceError = "Saved wardrobe includes an unknown part."
        }
      }
    } catch {
      lookPersistenceError = "Saved candidate wardrobe could not be read; using default."
    }

    do {
      if let savedProfile = try profileStore.loadBaseProfile(accountKey: accountKey) {
        playerBases = savedProfile
        hasCompletedQuiz = true
      } else {
        hasCompletedQuiz = false
      }
    } catch {
      hasCompletedQuiz = false
      profilePersistenceError = "Saved alignment profile could not be read; using defaults."
    }
    hasCompletedFirstTurn = profileStore.loadHasCompletedFirstTurn(accountKey: accountKey)
    let savedPartyId = profileStore.loadPartyId(accountKey: accountKey)
    playerPartyId = PoliticalPartyCatalog.resolve(partyId: savedPartyId, for: playerBases).id
    do {
      if let savedStage = try profileStore.loadStageLook(accountKey: accountKey) {
        playerStageLook = savedStage
        if !savedStage.isValid {
          stagePersistenceError = "Update to see new stage gear."
        }
      }
    } catch {
      stagePersistenceError = "Saved theater stage could not be read; using default."
    }
  }

  private func persistLook() {
    do {
      try profileStore.saveLook(playerLook, accountKey: accountKey)
      lookPersistenceError = nil
    } catch {
      lookPersistenceError = "Could not save candidate wardrobe."
    }
  }

  private func persistStageLook() {
    do {
      try profileStore.saveStageLook(playerStageLook, accountKey: accountKey)
      stagePersistenceError = nil
    } catch {
      stagePersistenceError = "Could not save theater stage."
    }
  }

  private func persistBaseProfile() {
    do {
      try profileStore.saveBaseProfile(playerBases, accountKey: accountKey)
      profilePersistenceError = nil
    } catch {
      profilePersistenceError = "Could not save alignment profile."
    }
  }

  // MARK: - Deterministic Launch Staging (Screenshots & XCUITests)

  #if DEBUG
    private func applyInitialStage(_ stage: String) {
      // Keep deterministic launch staging isolated from prior UI-test UserDefaults mutations.
      playerLook = stage == "customizer" ? .octopusDiva : .boarMagnate
      playerBases = .defaultSurrealProfile
      hasCompletedQuiz = (stage != "home-first-launch")
      hasCompletedFirstTurn = (stage != "debate-first-turn")

      switch stage {
      case "home":
        screen = .home
      case "quiz":
        openAlignmentQuiz()
        if let q0 = quizQuestions.first {
          quizAnswers[q0.id] = .liberal
        }
        if quizQuestions.count > 1 {
          quizIndex = 1
          quizAnswers[quizQuestions[1].id] = .liberal
        }
      case "customizer":
        openCustomizer()
      #if DEBUG
        case "customizer-unhinged":
          openCustomizer()
          playerLook = CandidateLook(
            head: "boar",
            arms: "tentacles",
            legs: "talons",
            body: "vulture_ruff",
            outfit: "morning_coat",
            hair: "slicked_part",
            hat: "top_hat",
            glasses: "none",
            lapel: "carnation",
            silkColor: AccessoryPalette.emerald.rawValue,
            slotColors: [
              .head: 0x2855C7,
              .outfit: 0x993440,
              .arms: 0x96B82E,
              .legs: 0xD49A2A,
            ]
          )
        case "customizer-pass1":
          openCustomizer()
          playerLook = CandidateLook(
            head: "boar",
            arms: "tentacles",
            legs: "talons",
            body: "vulture_ruff",
            outfit: "morning_coat",
            hair: "none",
            hat: "top_hat",
            glasses: "none",
            lapel: "none",
            silkColor: AccessoryPalette.emerald.rawValue
          )
          customizerPreviewLook = CandidateLook(
            head: "boar",
            arms: "tentacles",
            legs: "talons",
            body: "velvet_bow",
            outfit: "morning_coat",
            hair: "powdered_wig",
            hat: "gilded_fez",
            glasses: "cat_eye",
            lapel: "gilded_gavel",
            silkColor: AccessoryPalette.emerald.rawValue,
            slotColors: [
              .outfit: 0x2855C7,
              .arms: 0xCF387A,
              .hat: 0xD93829,
            ]
          )
        case "customizer-emotes":
          openCustomizer()
          playerLook = CandidateLook(
            head: "boar",
            arms: "tentacles",
            legs: "spats",
            body: "boar_ruff",
            outfit: "morning_coat",
            hair: "none",
            hat: "top_hat",
            glasses: "none",
            lapel: "carnation",
            silkColor: AccessoryPalette.vermilion.rawValue,
            slotColors: [
              .outfit: 0x2855C7,
              .arms: 0xCF387A,
            ]
          )
          customizerPreviewLook = CandidateLook(
            head: "boar",
            arms: "tentacles",
            legs: "spats",
            body: "velvet_bow",
            outfit: "morning_coat",
            hair: "none",
            hat: "gilded_fez",
            glasses: "cat_eye",
            lapel: "carnation",
            silkColor: AccessoryPalette.vermilion.rawValue,
            slotColors: [
              .outfit: 0x2855C7,
              .arms: 0xCF387A,
            ],
            celebration: "grand_encore",
            reaction: "dramatic_faint",
            dance: "charleston"
          )
          customizerPreviewPose = .dancing
      #endif
      case "debate":
        startMatch()
      #if DEBUG
        case "debate-opera":
          playerLook = CandidateLook(
            head: "boar",
            arms: "tentacles",
            legs: "spats",
            body: "velvet_bow",
            outfit: "morning_coat",
            hair: "powdered_wig",
            hat: "gilded_fez",
            glasses: "cat_eye",
            lapel: "gilded_gavel",
            silkColor: AccessoryPalette.vermilion.rawValue,
            slotColors: [.outfit: 0x2855C7, .arms: 0xCF387A]
          )
          playerStageLook = .midnightGrandOpera
          startMatch()
        case "debate-mix":
          playerLook = CandidateLook(
            head: "octopus",
            arms: "mechanical",
            legs: "talons",
            body: "pleated_ascot",
            outfit: "brass_vest",
            hat: "straw_boater",
            glasses: "aviator_goggles",
            lapel: "crescent_moon",
            silkColor: AccessoryPalette.gold.rawValue,
            slotColors: [.head: 0x3D6FE0, .outfit: 0x993440]
          )
          playerStageLook = StageLook(
            themeId: StageCatalog.standardBroadsheetId,
            podiumId: StageCatalog.grandOperaPodiumId,
            lightingId: StageCatalog.gildedFootlightsId,
            chromeId: StageCatalog.parchmentGildedChromeId,
            pinwheelId: StageCatalog.gildedOperaPinwheelId
          )
          startMatch()
        case "result-opera":
          playerStageLook = .midnightGrandOpera
          startMatch()
          var steps = 0
          let maxSteps = rules.maxTotalTurns + 2
          while screen != .result, steps < maxSteps {
            let pick = availableOptions[steps % max(1, availableOptions.count)]
            castBallot(pick)
            advanceAfterReveal()
            steps += 1
          }
        case "customizer-stage-opera":
          openCustomizer()
          playerLook = CandidateLook(
            head: "boar",
            arms: "tentacles",
            legs: "spats",
            body: "velvet_bow",
            outfit: "morning_coat",
            hat: "gilded_fez",
            glasses: "cat_eye",
            silkColor: AccessoryPalette.gold.rawValue,
            slotColors: [.outfit: 0x993440, .arms: 0x1FA3A8]
          )
          customizerPreviewStageLook = .midnightGrandOpera
      #endif
      case "focus":
        startMatch()
        focusedIdeology = currentAnchor.shifted(by: -1)
      case "reveal-win":
        stageReveal(desiredWinner: .you)
      case "reveal-tie":
        stageReveal(desiredWinner: .none)
      case "roadmap":
        startMatch()
        if let opt = availableOptions.first {
          castBallot(opt)
          advanceAfterReveal()
        }
        isShowingRoadmap = true
      case "result":
        startMatch()
        var steps = 0
        let maxSteps = rules.maxTotalTurns + 2
        while screen != .result, steps < maxSteps {
          let pick = availableOptions[steps % max(1, availableOptions.count)]
          castBallot(pick)
          advanceAfterReveal()
          steps += 1
        }
      #if DEBUG
        case "online-home", "online-signin", "online-username", "online-consent",
          "online-account", "online-account-badges", "online-delete-confirm",
          "online-delete-receipt", "online-session-moved", "online-report-player",
          "online-blocked-players":
          screen = .home
        case "league-standings", "league-showcase", "league-unranked", "league-hall",
          "league-hall-closing", "league-matrix", "league-loyalty", "league-parts",
          "league-privacy-gate", "league-stats", "league-player-profile":
          screen = .league
        case "pass-hub", "pass-purchase", "pass-dual-track", "pass-claim-stamp":
          screen = .passHub
        case "party-hq":
          playerBases = PoliticalPartyCatalog.taurineThicknecks.fixedPlatform ?? playerBases
          playerPartyId = PoliticalPartyCatalog.taurineThicknecksID
          hasCompletedQuiz = true
          playerStageLook = .standardBroadsheet
          debugPartyHQTrailingPreview = false
          debugPartyHQBossPoseOverride = .smug
          screen = .partyHQ
        case "party-hq-trailing":
          playerBases = PoliticalPartyCatalog.cryptoKeepers.fixedPlatform ?? playerBases
          playerPartyId = PoliticalPartyCatalog.cryptoKeepersID
          hasCompletedQuiz = true
          playerStageLook = .parlorEmeraldSpeakeasy
          debugPartyHQTrailingPreview = true
          debugPartyHQBossPoseOverride = .deadlock
          screen = .partyHQ
        case "party-hq-opera":
          playerBases = PoliticalPartyCatalog.witchesAndStitches.fixedPlatform ?? playerBases
          playerPartyId = PoliticalPartyCatalog.witchesAndStitchesID
          hasCompletedQuiz = true
          playerStageLook = .midnightGrandOpera
          debugPartyHQTrailingPreview = false
          debugPartyHQBossPoseOverride = .speaking
          screen = .partyHQ
        case "online-queue":
          screen = .home
          isOnlineSession = true
          isSearchingOnline = true
          linkStatus = .live
          queueProgress = QueueProgress(waitedMs: 14_000, ratingBracket: 150)
        case "online-queue-closing":
          screen = .home
          isOnlineSession = true
          isSearchingOnline = true
          linkStatus = .live
          queueProgress = QueueProgress(
            waitedMs: 18_000,
            ratingBracket: 150,
            hold: .seasonRollingOver
          )
        case "online-queue-computer":
          screen = .home
          isOnlineSession = true
          isSearchingOnline = true
          linkStatus = .live
          queueProgress = QueueProgress(
            waitedMs: 32_000,
            ratingBracket: 250,
            computerOffer: ClientComputerOffer(
              options: [
                ClientComputerStakeOption(difficulty: .easy, winDelta: 1, lossDelta: -4),
                ClientComputerStakeOption(difficulty: .medium, winDelta: 3, lossDelta: -5),
                ClientComputerStakeOption(difficulty: .hard, winDelta: 6, lossDelta: -6),
              ],
              isCapped: false,
              seasonNetGain: 12,
              seasonCap: 30
            )
          )
        case "online-debate", "online-reconnecting", "online-forfeit-confirm",
          "online-result-forfeit", "online-result-elo", "debate-v4-stakes",
          "debate-rival-card", "online-result-rematch":
          stageDebugOnlineDebate(stage)
        case "stage3d-quiz-blind", "stage3d-party-reveal", "stage3d-wheel-turn",
          "stage3d-wheel-focused", "stage3d-wheel-bottom", "stage3d-home-party",
          "debate-flipflop", "debate-same-party", "debate-help", "home-opera",
          "league-election", "online-friend-challenge", "debate-general-election",
          "debate-party-primary", "result-election", "title-splash",
          "home-first-launch", "debate-first-turn", "reveal-beat1",
          "reveal-beat2-sweep", "reveal-beat2-clash", "result-pass-unlock",
          "result-pass-info", "result-rematch-hint", "home-practice-setup",
          "debate-realpolitik-flash", "quiz-party-stamped", "online-debate-locked",
          "debate-grudge-banner":
          stageDebugTrack3D(stage)
      #endif
      default:
        break
      }
    }

    private func stageReveal(
      desiredWinner: RelativeWinner,
      beat: MatchRevealBeat = .verdict
    ) {
      startMatch()
      guard let localDriver = driver as? LocalMatchDriver else { return }
      var fallbackTurn: (resolution: VisibleTurnResolution, board: MatchBoard)?
      var preferredTurn: (resolution: VisibleTurnResolution, board: MatchBoard)?
      outer: for p1Pick in Ideology.allCases {
        for p2Pick in Ideology.allCases {
          if let candidate = try? localDriver.stageFirstTurn(
            playerPick: p1Pick, opponentPick: p2Pick),
            candidate.resolution.winner == desiredWinner
          {
            if fallbackTurn == nil {
              fallbackTurn = candidate
            }
            if desiredWinner == .none || candidate.resolution.resolutionKind == .standardWin {
              preferredTurn = candidate
              break outer
            }
          }
        }
      }
      guard let staged = preferredTurn ?? fallbackTurn else {
        assertionFailure("Debug stageReveal failed to find winner \(desiredWinner)")
        return
      }
      cancelRevealBeatTask()
      replaceBoard(with: staged.board)
      lastResolution = staged.resolution
      revealOpeningSpeaker = deterministicOpeningSpeaker(for: staged.resolution)
      revealBeat = beat
      focusedIdeology = nil
    }
  #endif

  #if DEBUG
    private func stageDebugOnlineDebate(_ stage: String) {
      var rng = SeededRandomNumberGenerator(seed: 1924)
      let state = MatchState.start(
        p1Bases: playerBases,
        p2Bases: .uniform(.conservative),
        rules: .standardOnline,
        using: &rng
      )
      let now = nowProvider()
      let deadline = TurnDeadline(
        turnIndex: 0,
        opensAt: now - .seconds(2),
        closesAt: now + .seconds(18),
        limitMs: 20_000
      )
      let onlineBoard = MatchBoard(
        visibleState: state.visibleState(for: .playerOne),
        rules: .standardOnline,
        opponentLook: .vultureSenator,
        opponentName: "LordOctavius",
        yourUsername: "BaronessVex",
        opponentUsername: "LordOctavius",
        deadline: deadline,
        isOnline: true
      )
      isOnlineSession = true
      isSearchingOnline = false
      replaceBoard(with: onlineBoard)

      switch stage {
      case "online-debate":
        screen = .debate
        linkStatus = .live
        isOpponentConnected = true
        opponentLockedTurnIndex = 0
      case "online-reconnecting":
        screen = .debate
        linkStatus = .reconnecting
        isOpponentConnected = false
      case "online-forfeit-confirm":
        screen = .debate
        linkStatus = .live
        isOpponentConnected = true
        isShowingForfeitConfirm = true
      case "online-result-forfeit":
        screen = .result
        linkStatus = .idle
        matchEnding = MatchEnding(
          outcome: .youWon,
          endReason: .forfeitQuit,
          yourTotalHalfPoints: 0,
          opponentTotalHalfPoints: 0,
          summaryMessage: "Your rival left the chamber."
        )
      case "online-result-elo":
        var completedState = MatchState.start(
          p1Bases: .uniform(.liberal),
          p2Bases: .uniform(.conservative),
          rules: .standardOnline,
          using: &rng
        )
        // 9 legal turns summing cleanly to 14 half-points (7.0) vs 9 half-points (4.5).
        let scriptedTurns: [(Ideology, Ideology)] = [
          (.liberal, .moderate),
          (.liberal, .moderate),
          (.liberal, .moderate),
          (.moderate, .conservative),
          (.liberal, .conservative),
          (.radical, .reactionary),
          (.radical, .reactionary),
          (.liberal, .radical),
          (.radical, .radical),
        ]
        for (turnIndex, pair) in scriptedTurns.enumerated() {
          do {
            let step1 = try MatchReducer.reduce(
              state: completedState,
              event: .submitMove(seat: .playerOne, turnIndex: turnIndex, ideology: pair.0)
            )
            let step2 = try MatchReducer.reduce(
              state: step1.state,
              event: .submitMove(seat: .playerTwo, turnIndex: turnIndex, ideology: pair.1)
            )
            completedState = step2.state
          } catch {
            assertionFailure("Invalid scripted debug turn \(turnIndex): \(error)")
          }
        }
        let completedBoard = MatchBoard(
          visibleState: completedState.visibleState(for: .playerOne),
          rules: .standardOnline,
          opponentLook: .vultureSenator,
          opponentName: "LordOctavius",
          yourUsername: "BaronessVex",
          opponentUsername: "LordOctavius",
          deadline: nil,
          isOnline: true
        )
        replaceBoard(with: completedBoard)
        screen = .result
        linkStatus = .idle
        matchEnding = MatchEnding(
          outcome: .youWon,
          endReason: .completed,
          yourTotalHalfPoints: completedState.p1HalfPoints,
          opponentTotalHalfPoints: completedState.p2HalfPoints,
          summaryMessage: nil,
          yourRating: ClientRatingChange(before: 1_268, after: 1_284),
          previousLifetimeBestElo: 1_512
        )
      case "debate-v4-stakes", "debate-rival-card":
        var v4Rng = SeededRandomNumberGenerator(seed: 1928)
        let v4State = MatchState.start(
          p1Bases: playerBases,
          p2Bases: .uniform(.conservative),
          rules: .v4Online,
          using: &v4Rng
        )
        let sampleSeries = VisibleRematchSeries(
          seriesId: "debug-series-v4",
          stage: .doubleDown,
          gameNumber: 2,
          stakesMultiplier: 2,
          yourWins: 1,
          opponentWins: 0,
          draws: 0,
          nextAvailableStage: nil
        )
        let sampleCard = PlayerReportCard(
          completedHumanMatches: 24,
          minimumMatchesRequired: 10,
          hasEnoughData: true,
          wins: 15,
          losses: 7,
          draws: 2,
          recentForm: [.you, .you, .opponent, .you, .none],
          strongestCategory: .monetarySurrealism,
          weakestCategory: .celestialCustoms,
          loyaltyRateBps: 6_400,
          holdRateBps: 3_800,
          averagePickMilliseconds: 4_800,
          postWinHoldRateBps: 5_200,
          postLossShiftRateBps: 7_400,
          comebackWins: 4
        )
        let v4Board = MatchBoard(
          visibleState: v4State.visibleState(for: .playerOne),
          rules: .v4Online,
          opponentLook: .vultureSenator,
          opponentName: "LordOctavius",
          yourUsername: "BaronessVex",
          opponentUsername: "LordOctavius",
          deadline: deadline,
          isOnline: true,
          opponentUserId: UUID(uuidString: "BBBBBBBB-CCCC-DDDD-EEEE-FFFFFFFFFFFF")!,
          series: stage == "debate-v4-stakes" ? sampleSeries : nil,
          opponentReportCard: sampleCard
        )
        rematchSeries = v4Board.series
        replaceBoard(with: v4Board)
        screen = .debate
        linkStatus = .live
        isOpponentConnected = true
        isShowingRivalReportCard = (stage == "debate-rival-card")

      case "online-result-rematch":
        var v5Rng = SeededRandomNumberGenerator(seed: 1929)
        let v5State = MatchState.start(
          p1Bases: playerBases,
          p2Bases: .uniform(.conservative),
          rules: .v5Online,
          using: &v5Rng
        )
        replaceBoard(
          with: MatchBoard(
            visibleState: v5State.visibleState(for: .playerOne),
            rules: .v5Online,
            opponentLook: .vultureSenator,
            opponentName: "LordOctavius",
            yourUsername: "BaronessVex",
            opponentUsername: "LordOctavius",
            deadline: deadline,
            isOnline: true
          )
        )
        let seriesTied = VisibleRematchSeries(
          seriesId: "debug-series-tied",
          stage: .doubleDown,
          gameNumber: 2,
          stakesMultiplier: 2,
          yourWins: 1,
          opponentWins: 1,
          draws: 0,
          nextAvailableStage: .realpolitik
        )
        rematchSeries = seriesTied
        rematchWindowDeadline = now + .seconds(24)
        incomingRematchOffer = ClientRematchOffer(
          seriesId: "debug-series-tied",
          nextStage: .realpolitik,
          stakesMultiplier: 3,
          offeredByOpponent: true,
          expiresInMs: 24_000
        )
        rematchStatusNotice = "Rival challenged you to REALPOLITIK 3×!"
        screen = .result
        linkStatus = .live
        matchEnding = MatchEnding(
          outcome: .youWon,
          endReason: .completed,
          yourTotalHalfPoints: 30,
          opponentTotalHalfPoints: 28,
          summaryMessage: nil,
          yourRating: ClientRatingChange(before: 1_284, after: 1_316),
          previousLifetimeBestElo: 1_512,
          series: seriesTied,
          rematchWindowMs: 30_000,
          opponentIsComputer: false
        )

      default:
        break
      }
    }

    private func stageDebugTrack3D(_ stage: String) {
      let splitTicketProfile = CategoryBaseProfile(
        bases: [
          .monetarySurrealism: .conservative,
          .impossibleTransit: .conservative,
          .publicSpectacle: .liberal,
          .parlorBureaucracy: .radical,
          .celestialCustoms: .liberal,
          .landAndIndustry: .liberal,
          .healthAndWelfare: .moderate,
        ],
        defaultBase: .liberal
      )

      switch stage {
      case "stage3d-quiz-blind":
        openAlignmentQuiz()
        for idx in 0..<min(3, quizQuestions.count) {
          quizAnswers[quizQuestions[idx].id] = .liberal
        }
        if quizQuestions.count > 3 {
          quizIndex = 3
          quizAnswers[quizQuestions[3].id] = .radical
        }

      case "stage3d-party-reveal":
        var answers: [TopicCategory: [Ideology]] = [:]
        for category in TopicCategory.allCases {
          let base = splitTicketProfile.base(for: category)
          answers[category] = [base, base, base]
        }
        let eval = PoliticalPartyCatalog.evaluateQuiz(answersByCategory: answers)
        playerBases = eval.profile
        playerPartyId = eval.recommendedParty.id
        latestQuizEvaluation = eval
        selectedPartyIdInReveal = eval.recommendedParty.id
        screen = .quizResult

      case "stage3d-wheel-turn", "stage3d-wheel-focused", "stage3d-wheel-bottom", "debate-flipflop",
        "debate-help":
        let isBottomStage = stage == "stage3d-wheel-bottom"
        let isFlipFlopStage = stage == "debate-flipflop"
        let isHelpStage = stage == "debate-help"
        let yourBases = CategoryBaseProfile.uniform(isBottomStage ? .moderate : .radical)
        let yourPartyBases = CategoryBaseProfile.uniform(.liberal)
        let oppBases = CategoryBaseProfile.uniform(.conservative)
        let oppPartyBases = CategoryBaseProfile.uniform(.conservative)
        var v6Rng = SeededRandomNumberGenerator(seed: 1926)
        let schedule = DebatePrompts.drawSchedule(rules: .v6Offline, using: &v6Rng)
        var v6State = MatchState(
          p1Bases: yourBases,
          p2Bases: oppBases,
          rules: .v6Offline,
          schedule: schedule,
          p1StartingAnchor: isBottomStage ? .moderate : .radical,
          p2StartingAnchor: .conservative,
          p1PartyId: PoliticalPartyCatalog.taurineThicknecksID,
          p2PartyId: PoliticalPartyCatalog.bleachedBrassID,
          p1PartyBases: yourPartyBases,
          p2PartyBases: oppPartyBases
        )
        if isBottomStage {
          let driftTurns: [(Ideology, Ideology)] = [
            (.moderate, .reactionary),
            (.moderate, .radical),
          ]
          for (turnIdx, pair) in driftTurns.enumerated() {
            do {
              let s1 = try MatchReducer.reduce(
                state: v6State,
                event: .submitMove(seat: .playerOne, turnIndex: turnIdx, ideology: pair.0)
              )
              let s2 = try MatchReducer.reduce(
                state: s1.state,
                event: .submitMove(seat: .playerTwo, turnIndex: turnIdx, ideology: pair.1)
              )
              v6State = s2.state
            } catch {
              assertionFailure("Debug stage3d-wheel-bottom drift turn failed: \(error)")
            }
          }
        }
        let v6Board = MatchBoard(
          visibleState: v6State.visibleState(for: .playerOne),
          rules: .v6Offline,
          opponentLook: .vultureSenator,
          opponentName: "Vulture Senator",
          stage: activeMatchStage
        )
        playerBases = yourBases
        playerPartyId = PoliticalPartyCatalog.taurineThicknecksID
        isOnlineSession = false
        replaceBoard(with: v6Board)
        screen = .debate
        if isFlipFlopStage {
          focusedIdeology = .conservative
        } else {
          focusedIdeology = stage == "stage3d-wheel-focused" ? .liberal : nil
        }
        isShowingHelpSheet = isHelpStage

      case "debate-same-party":
        let yourBases = CategoryBaseProfile.uniform(.liberal)
        let oppBases = CategoryBaseProfile.uniform(.conservative)
        let party = PoliticalPartyCatalog.taurineThicknecks
        let yourPartyBases = party.platformProfile(for: yourBases)
        let oppPartyBases = party.platformProfile(for: oppBases)
        var spRng = SeededRandomNumberGenerator(seed: 1926)
        let schedule = DebatePrompts.drawSchedule(rules: .v6Offline, using: &spRng)
        let spState = MatchState(
          p1Bases: yourBases,
          p2Bases: oppBases,
          rules: .v6Offline,
          schedule: schedule,
          p1StartingAnchor: .radical,
          p2StartingAnchor: .conservative,
          p1PartyId: party.id,
          p2PartyId: party.id,
          p1PartyBases: yourPartyBases,
          p2PartyBases: oppPartyBases
        )
        let spBoard = MatchBoard(
          visibleState: spState.visibleState(for: .playerOne),
          rules: .v6Offline,
          opponentLook: .vultureSenator,
          opponentName: "Vulture Senator",
          stage: activeMatchStage
        )
        playerBases = yourBases
        playerPartyId = party.id
        isOnlineSession = false
        replaceBoard(with: spBoard)
        screen = .debate
        focusedIdeology = nil

      case "title-splash":
        isShowingTitleSplash = true
        titleSplashAutoDismissDuration = nil
        screen = .home

      case "home-first-launch":
        hasCompletedQuiz = false
        hasCompletedFirstTurn = false
        screen = .home

      case "debate-first-turn":
        hasCompletedFirstTurn = false
        startMatch()
        focusedIdeology = nil

      case "reveal-beat1":
        stageReveal(desiredWinner: .you, beat: .openingSpeaker)

      case "reveal-beat2-sweep":
        stagePollSweepReveal()

      case "reveal-beat2-clash":
        stageConvictionClashReveal()

      case "home-opera":
        playerBases = splitTicketProfile
        playerPartyId = PoliticalPartyCatalog.taurineThicknecksID
        playerStageLook = .midnightGrandOpera
        screen = .home

      case "stage3d-home-party":
        playerBases = splitTicketProfile
        playerPartyId = PoliticalPartyCatalog.taurineThicknecksID
        screen = .home

      case "league-election":
        playerBases = splitTicketProfile
        playerPartyId = PoliticalPartyCatalog.hornedUpID
        screen = .league

      case "online-friend-challenge":
        playerBases = splitTicketProfile
        playerPartyId = PoliticalPartyCatalog.hornedUpID
        screen = .home

      case "debate-general-election", "debate-party-primary", "debate-grudge-banner":
        let isPrimary = stage == "debate-party-primary"
        let isGrudge = stage == "debate-grudge-banner"
        let yourPartyId =
          isGrudge
          ? PoliticalPartyCatalog.witchesAndStitchesID : PoliticalPartyCatalog.hornedUpID
        let oppPartyId =
          isPrimary
          ? PoliticalPartyCatalog.hornedUpID
          : (isGrudge
            ? PoliticalPartyCatalog.cryptoKeepersID : PoliticalPartyCatalog.taurineThicknecksID)
        let yourParty = PoliticalPartyCatalog.party(id: yourPartyId) ?? PoliticalPartyCatalog.all[0]
        let oppParty = PoliticalPartyCatalog.party(id: oppPartyId) ?? PoliticalPartyCatalog.all[1]
        let yourBases = splitTicketProfile
        let oppBases =
          isPrimary ? splitTicketProfile : CategoryBaseProfile.uniform(.conservative)
        var rng = SeededRandomNumberGenerator(seed: 1926)
        let schedule = DebatePrompts.drawSchedule(rules: .v6Online, using: &rng)
        let state = MatchState(
          p1Bases: yourBases,
          p2Bases: oppBases,
          rules: .v6Online,
          schedule: schedule,
          p1PartyId: yourParty.id,
          p2PartyId: oppParty.id,
          p1PartyBases: yourParty.platformProfile(for: yourBases),
          p2PartyBases: oppParty.platformProfile(for: oppBases)
        )
        let now = nowProvider()
        let banner: ClientMatchElectionBanner =
          isPrimary
          ? ClientMatchElectionBanner(
            context: .partyPrimary,
            yourPartyRank: 6,
            opponentPartyRank: 6,
            winPartyVotes: 0,
            lossPartyVotes: 0,
            yourCaucusRank: 14,
            opponentCaucusRank: 9
          )
          : ClientMatchElectionBanner(
            context: .generalElection,
            yourPartyRank: 6,
            opponentPartyRank: 1,
            winPartyVotes: 137,
            lossPartyVotes: -14
          )
        let board = MatchBoard(
          visibleState: state.visibleState(for: .playerOne),
          rules: .v6Online,
          opponentLook: .octopusDiva,
          opponentName: "MadameVelvet",
          yourUsername: "BaronessVex",
          opponentUsername: "MadameVelvet",
          deadline: TurnDeadline(
            turnIndex: 0,
            opensAt: now,
            closesAt: now + .seconds(18),
            limitMs: 20_000
          ),
          isOnline: true,
          stage: activeMatchStage,
          electionBanner: banner
        )
        playerBases = yourBases
        playerPartyId = yourParty.id
        isOnlineSession = true
        linkStatus = .live
        replaceBoard(with: board)
        electionSplashAutoDismissDuration = nil
        hasPresentedElectionSplashForMatch = true
        isShowingElectionSplash = true
        screen = .debate

      case "result-election":
        let yourParty =
          PoliticalPartyCatalog.party(id: PoliticalPartyCatalog.hornedUpID)
          ?? PoliticalPartyCatalog.all[0]
        let oppParty =
          PoliticalPartyCatalog.party(id: PoliticalPartyCatalog.taurineThicknecksID)
          ?? PoliticalPartyCatalog.all[1]
        var rng = SeededRandomNumberGenerator(seed: 1926)
        let schedule = DebatePrompts.drawSchedule(rules: .v6Online, using: &rng)
        let state = MatchState(
          p1Bases: splitTicketProfile,
          p2Bases: .uniform(.conservative),
          rules: .v6Online,
          schedule: schedule,
          p1PartyId: yourParty.id,
          p2PartyId: oppParty.id,
          p1PartyBases: yourParty.platformProfile(for: splitTicketProfile),
          p2PartyBases: oppParty.platformProfile(for: .uniform(.conservative))
        )
        playerBases = splitTicketProfile
        playerPartyId = yourParty.id
        isOnlineSession = true
        linkStatus = .live
        replaceBoard(
          with: MatchBoard(
            visibleState: state.visibleState(for: .playerOne),
            rules: .v6Online,
            opponentLook: .octopusDiva,
            opponentName: "MadameVelvet",
            yourUsername: "BaronessVex",
            opponentUsername: "MadameVelvet",
            isOnline: true,
            stage: activeMatchStage,
            electionBanner: ClientMatchElectionBanner(
              context: .generalElection,
              yourPartyRank: 4,
              opponentPartyRank: 1,
              winPartyVotes: 137,
              lossPartyVotes: -14
            )
          )
        )
        matchEnding = MatchEnding(
          outcome: .youWon,
          endReason: .completed,
          yourTotalHalfPoints: 136,
          opponentTotalHalfPoints: 64,
          yourRating: ClientRatingChange(before: 1_284, after: 1_308),
          previousLifetimeBestElo: 1_512,
          electionResult: ClientMatchElectionResult(
            context: .generalElection,
            yourPartyVotesDelta: 137,
            yourPartyVotesTotal: 2_547,
            yourEffectiveVotes: 2_887,
            partyDisplayRankAfter: 4
          )
        )
        screen = .result

      case "result-pass-unlock", "result-pass-info", "result-rematch-hint":
        let yourParty =
          PoliticalPartyCatalog.party(id: PoliticalPartyCatalog.hornedUpID)
          ?? PoliticalPartyCatalog.all[0]
        let oppParty =
          PoliticalPartyCatalog.party(id: PoliticalPartyCatalog.taurineThicknecksID)
          ?? PoliticalPartyCatalog.all[1]
        var rng = SeededRandomNumberGenerator(seed: 1926)
        let schedule = DebatePrompts.drawSchedule(rules: .v6Online, using: &rng)
        let state = MatchState(
          p1Bases: splitTicketProfile,
          p2Bases: .uniform(.conservative),
          rules: .v6Online,
          schedule: schedule,
          p1PartyId: yourParty.id,
          p2PartyId: oppParty.id,
          p1PartyBases: yourParty.platformProfile(for: splitTicketProfile),
          p2PartyBases: oppParty.platformProfile(for: .uniform(.conservative))
        )
        playerBases = splitTicketProfile
        playerPartyId = yourParty.id
        isOnlineSession = true
        linkStatus = .live
        replaceBoard(
          with: MatchBoard(
            visibleState: state.visibleState(for: .playerOne),
            rules: .v6Online,
            opponentLook: .octopusDiva,
            opponentName: "MadameVelvet",
            yourUsername: "BaronessVex",
            opponentUsername: "MadameVelvet",
            isOnline: true,
            stage: activeMatchStage
          )
        )
        rematchSeries = VisibleRematchSeries(
          seriesId: "debug-pass-unlock-series",
          stage: .opening,
          gameNumber: 1,
          stakesMultiplier: 1,
          yourWins: 1,
          opponentWins: 0,
          draws: 0,
          nextAvailableStage: .doubleDown
        )
        rematchWindowDeadline = nowProvider() + .seconds(25)
        matchEnding = MatchEnding(
          outcome: .youWon,
          endReason: .completed,
          yourTotalHalfPoints: 148,
          opponentTotalHalfPoints: 52,
          yourRating: ClientRatingChange(before: 1_496, after: 1_524),
          previousLifetimeBestElo: 1_512,
          series: rematchSeries,
          rematchWindowMs: 25_000,
          electionResult: ClientMatchElectionResult(
            context: .generalElection,
            yourPartyVotesDelta: 152,
            yourPartyVotesTotal: 2_699,
            yourEffectiveVotes: 3_039,
            partyDisplayRankAfter: 3
          )
        )
        let season = PassCatalog.season1
        let lv4Threshold = season.levelThresholds[3]
        latestPassReward = Self.makePassRewardSummary(
          previousPoints: max(0, lv4Threshold - 40),
          newPoints: lv4Threshold + 60,
          ownsPass: true,
          season: season
        )
        screen = .result
        if stage == "result-pass-info" {
          activeResultOverlay = .passInfo
        } else if stage == "result-rematch-hint" {
          activeResultOverlay = .rematchHint
        }

      case "home-practice-setup":
        screen = .home
        isShowingPracticeSetup = true

      case "debate-realpolitik-flash":
        startMatch()
        rematchSeries = VisibleRematchSeries(
          seriesId: "debug-realpolitik-flash",
          stage: .realpolitik,
          gameNumber: 3,
          stakesMultiplier: 3,
          yourWins: 1,
          opponentWins: 1,
          draws: 0,
          nextAvailableStage: nil
        )
        dismissRematchEscalationFlash()
        rematchEscalationKicker = "SPECIAL EDITION · 1–1 DECIDER"
        rematchEscalationTitle = "REALPOLITIK 3×"
        rematchEscalationSubtitle = "Winner takes the entire Best-of-3 series."
        isRematchEscalationRealpolitik = true
        screen = .debate

      case "quiz-party-stamped":
        var answers: [TopicCategory: [Ideology]] = [:]
        for category in TopicCategory.allCases {
          let base = splitTicketProfile.base(for: category)
          answers[category] = [base, base, base]
        }
        let eval = PoliticalPartyCatalog.evaluateQuiz(answersByCategory: answers)
        playerBases = eval.profile
        playerPartyId = eval.recommendedParty.id
        latestQuizEvaluation = eval
        selectedPartyIdInReveal = eval.recommendedParty.id
        admittedPartyCharterId = eval.recommendedParty.id
        screen = .quizResult

      case "online-debate-locked":
        let yourParty = PoliticalPartyCatalog.taurineThicknecks
        let oppParty = PoliticalPartyCatalog.honestHairplugs
        var rng = SeededRandomNumberGenerator(seed: 1926)
        let schedule = DebatePrompts.drawSchedule(rules: .v6Online, using: &rng)
        let baseState = MatchState(
          p1Bases: splitTicketProfile,
          p2Bases: .uniform(.conservative),
          rules: .v6Online,
          schedule: schedule,
          p1StartingAnchor: .liberal,
          p2StartingAnchor: .conservative,
          p1PartyId: yourParty.id,
          p2PartyId: oppParty.id,
          p1PartyBases: yourParty.platformProfile(for: splitTicketProfile),
          p2PartyBases: oppParty.platformProfile(for: .uniform(.conservative))
        )
        let state =
          (try? MatchReducer.reduce(
            state: baseState,
            event: .submitMove(seat: .playerOne, turnIndex: 0, ideology: .liberal)
          ).state) ?? baseState
        let now = nowProvider()
        playerBases = splitTicketProfile
        playerPartyId = yourParty.id
        isOnlineSession = true
        linkStatus = .live
        isOpponentConnected = true
        replaceBoard(
          with: MatchBoard(
            visibleState: state.visibleState(for: .playerOne),
            rules: .v6Online,
            opponentLook: .vultureSenator,
            opponentName: "LordOctavius",
            yourUsername: "BaronessVex",
            opponentUsername: "LordOctavius",
            deadline: TurnDeadline(
              turnIndex: 0,
              opensAt: now - .seconds(3),
              closesAt: now + .seconds(17),
              limitMs: 20_000
            ),
            isOnline: true,
            stage: activeMatchStage
          )
        )
        focusedIdeology = .liberal
        lockedTurnIndex = 0
        screen = .debate

      default:
        break
      }
    }

    private func stagePollSweepReveal() {
      let yourBases = CategoryBaseProfile.uniform(.liberal)
      let oppBases = CategoryBaseProfile.uniform(.conservative)
      let party = PoliticalPartyCatalog.taurineThicknecks
      var rng = SeededRandomNumberGenerator(seed: 1926)
      let schedule = DebatePrompts.drawSchedule(rules: .v6Offline, using: &rng)
      let state = MatchState(
        p1Bases: yourBases,
        p2Bases: oppBases,
        rules: .v6Offline,
        schedule: schedule,
        p1StartingAnchor: .liberal,
        p2StartingAnchor: .moderate,
        p1PartyId: party.id,
        p2PartyId: PoliticalPartyCatalog.bleachedBrassID,
        p1PartyBases: CategoryBaseProfile.uniform(.liberal),
        p2PartyBases: CategoryBaseProfile.uniform(.moderate)
      )
      let prompt = schedule.prompt(forTurn: 0) ?? DebatePrompts.all[0]
      let resolution = VisibleTurnResolution(
        turnIndex: 8,
        isSuddenDeath: false,
        category: prompt.category,
        prompt: prompt,
        yourBase: .liberal,
        opponentBase: .moderate,
        yourPartyBase: .liberal,
        opponentPartyBase: .moderate,
        yourMove: .liberal,
        opponentMove: .moderate,
        yourAnchorAfter: .liberal,
        opponentAnchorAfter: .moderate,
        yourDeltaHalfPoints: 14,
        opponentDeltaHalfPoints: -14,
        yourTotalHalfPoints: 200,
        opponentTotalHalfPoints: 0,
        resolutionKind: .standardWin
      )
      playerBases = yourBases
      playerPartyId = party.id
      isOnlineSession = false
      cancelRevealBeatTask()
      replaceBoard(
        with: MatchBoard(
          visibleState: state.visibleState(for: .playerOne),
          rules: .v6Offline,
          opponentLook: .octopusDiva,
          opponentName: "Octopus Diva",
          stage: activeMatchStage
        )
      )
      lastResolution = resolution
      revealOpeningSpeaker = .opponent
      revealBeat = .verdict
      focusedIdeology = nil
      screen = .debate
    }

    private func stageConvictionClashReveal() {
      let yourBases = CategoryBaseProfile.uniform(.radical)
      let oppBases = CategoryBaseProfile.uniform(.moderate)
      let party = PoliticalPartyCatalog.witchesAndStitches
      var rng = SeededRandomNumberGenerator(seed: 1926)
      let schedule = DebatePrompts.drawSchedule(rules: .v6Offline, using: &rng)
      let state = MatchState(
        p1Bases: yourBases,
        p2Bases: oppBases,
        rules: .v6Offline,
        schedule: schedule,
        p1StartingAnchor: .radical,
        p2StartingAnchor: .reactionary,
        p1PartyId: party.id,
        p2PartyId: PoliticalPartyCatalog.honestHairplugsID,
        p1PartyBases: CategoryBaseProfile.uniform(.radical),
        p2PartyBases: CategoryBaseProfile.uniform(.conservative)
      )
      let prompt = schedule.prompt(forTurn: 0) ?? DebatePrompts.all[0]
      let resolution = VisibleTurnResolution(
        turnIndex: 2,
        isSuddenDeath: false,
        category: prompt.category,
        prompt: prompt,
        yourBase: .radical,
        opponentBase: .moderate,
        yourPartyBase: .radical,
        opponentPartyBase: .conservative,
        yourMove: .radical,
        opponentMove: .reactionary,
        yourAnchorAfter: .radical,
        opponentAnchorAfter: .reactionary,
        yourDeltaHalfPoints: 14,
        opponentDeltaHalfPoints: -14,
        yourTotalHalfPoints: 114,
        opponentTotalHalfPoints: 86,
        resolutionKind: .convictionClash
      )
      playerBases = yourBases
      playerPartyId = party.id
      isOnlineSession = false
      cancelRevealBeatTask()
      replaceBoard(
        with: MatchBoard(
          visibleState: state.visibleState(for: .playerOne),
          rules: .v6Offline,
          opponentLook: .vultureSenator,
          opponentName: "Vulture Senator",
          stage: activeMatchStage
        )
      )
      lastResolution = resolution
      revealOpeningSpeaker = .opponent
      revealBeat = .verdict
      focusedIdeology = nil
      screen = .debate
    }
  #endif

  private func describe(_ problem: MoveProblem) -> String {
    switch problem {
    case .matchFinished:
      return "This debate has already concluded."
    case .alreadySubmitted:
      return "A ballot was already recorded for this turn."
    case .staleTurn:
      return "That turn has already closed."
    case .outOfWindow:
      return "That stance is locked on the current wheel rotation."
    case .alreadyInMatch:
      return "Rejoining your active online debate."
    case .transportError(let message):
      return message
    }
  }

  private static func matchSeed(from baseSeed: UInt64, matchIndex: UInt64) -> UInt64 {
    baseSeed &+ (matchIndex &* 10_007)
  }
}

extension CategoryBaseProfile {
  /// Default varied 5-category profile before the player takes the Alignment Quiz.
  public static let defaultSurrealProfile = CategoryBaseProfile(
    bases: [
      .monetarySurrealism: .liberal,
      .impossibleTransit: .conservative,
      .publicSpectacle: .radical,
      .parlorBureaucracy: .moderate,
      .celestialCustoms: .reactionary,
    ],
    defaultBase: .liberal
  )
}
