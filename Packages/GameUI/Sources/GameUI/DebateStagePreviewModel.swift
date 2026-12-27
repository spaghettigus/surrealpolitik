import GameCore
import Observation

/// Preview screen model for Look A ("Broadsheet Extra").
/// Delegates all scoring rules to GameCore and stores scores as integer half-points.
@MainActor
@Observable
public final class DebateStagePreviewModel {
  public private(set) var prompt: DebatePrompt
  public private(set) var currentTurn: Int
  public private(set) var totalTurns: Int
  public private(set) var playerHalfPoints: Int
  public private(set) var opponentHalfPoints: Int
  public private(set) var playerBase: Ideology
  public private(set) var opponentBase: Ideology
  public private(set) var playerLook: AvatarLook
  public private(set) var opponentLook: AvatarLook
  public private(set) var selectedIdeology: Ideology
  public private(set) var selectionFeedbackCount: Int = 0
  public private(set) var castFeedbackCount: Int = 0
  public private(set) var playerShoutCount: Int = 0
  public private(set) var lastCastIdeology: Ideology?

  private let rules: RuleSet

  public init(
    prompt: DebatePrompt = DebatePrompts.all[0],
    currentTurn: Int = 2,
    totalTurns: Int = 5,
    playerHalfPoints: Int = 4,
    opponentHalfPoints: Int = 3,
    playerBase: Ideology = .radical,
    opponentBase: Ideology = .conservative,
    playerLook: AvatarLook = .boarMagnate,
    opponentLook: AvatarLook = .vultureSenator,
    selectedIdeology: Ideology = .radical,
    rules: RuleSet = RuleSet()
  ) {
    self.prompt = prompt
    self.currentTurn = currentTurn
    self.totalTurns = totalTurns
    self.playerHalfPoints = playerHalfPoints
    self.opponentHalfPoints = opponentHalfPoints
    self.playerBase = playerBase
    self.opponentBase = opponentBase
    self.playerLook = playerLook
    self.opponentLook = opponentLook
    self.selectedIdeology = selectedIdeology
    self.rules = rules
  }

  public var topRowIdeologies: [Ideology] {
    Array(Ideology.allCases.prefix(3))
  }

  public var bottomRowIdeologies: [Ideology] {
    Array(Ideology.allCases.dropFirst(3))
  }

  public var playerScoreText: String {
    Self.formatHalfPoints(playerHalfPoints)
  }

  public var opponentScoreText: String {
    Self.formatHalfPoints(opponentHalfPoints)
  }

  public func select(_ ideology: Ideology) {
    guard selectedIdeology != ideology else { return }
    selectedIdeology = ideology
    selectionFeedbackCount += 1
  }

  public func castBallot() {
    lastCastIdeology = selectedIdeology
    castFeedbackCount += 1
    playerShoutCount += 1
  }

  /// Derives the win payoff badge directly from GameCore scoring rules.
  public func payoffBadge(for ideology: Ideology) -> String {
    let halfPoints = Scoring.halfPointsForWin(
      pick: ideology,
      base: playerBase,
      rules: rules
    )
    return Self.formatMultiplier(halfPoints: halfPoints)
  }

  public static func formatHalfPoints(_ halfPoints: Int) -> String {
    let whole = halfPoints / 2
    let decimal = halfPoints.isMultiple(of: 2) ? 0 : 5
    return "\(whole).\(decimal)"
  }

  private static func formatMultiplier(halfPoints: Int) -> String {
    let whole = halfPoints / 2
    if halfPoints.isMultiple(of: 2) {
      return "\(whole)x"
    }
    return "\(whole).5x"
  }
}
