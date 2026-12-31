import Foundation
import GameClient
import GameCore

/// When the current turn opens and closes on this device's clock. Offline boards carry none.
public nonisolated struct TurnDeadline: Sendable, Equatable {
  public let turnIndex: Int
  public let opensAt: ContinuousClock.Instant
  public let closesAt: ContinuousClock.Instant
  public let limitMs: Int

  public init(
    turnIndex: Int,
    opensAt: ContinuousClock.Instant,
    closesAt: ContinuousClock.Instant,
    limitMs: Int
  ) {
    self.turnIndex = turnIndex
    self.opensAt = opensAt
    self.closesAt = closesAt
    self.limitMs = limitMs
  }
}

/// Everything a driver needs to set up one match.
public nonisolated struct MatchRequest: Sendable, Equatable {
  public let playerBases: CategoryBaseProfile
  public let playerPartyId: String?
  public let playerLook: CandidateLook
  public let playerStageLook: StageLook
  public let opponentStrategy: ComputerStrategy
  public let rules: RuleSet
  /// Restarts the driver's randomness from this seed; `nil` continues its current random stream.
  public let seed: UInt64?
  /// Optional rematch series state for offline Practice Double Down / REALPOLITIK chains.
  public let series: RematchSeriesState?

  public init(
    playerBases: CategoryBaseProfile,
    playerPartyId: String? = nil,
    playerLook: CandidateLook,
    playerStageLook: StageLook = .standardBroadsheet,
    opponentStrategy: ComputerStrategy,
    rules: RuleSet,
    seed: UInt64? = nil,
    series: RematchSeriesState? = nil
  ) {
    self.playerBases = playerBases
    self.playerPartyId = playerPartyId
    self.playerLook = playerLook
    self.playerStageLook = playerStageLook
    self.opponentStrategy = opponentStrategy
    self.rules = rules
    self.seed = seed
    self.series = series
  }
}

/// The whole match as the local player may see it.
public nonisolated struct MatchBoard: Sendable, Equatable {
  public let visibleState: PlayerVisibleMatchState
  public let rules: RuleSet
  public let opponentLook: CandidateLook
  public let opponentName: String
  public let yourUsername: String?
  public let opponentUsername: String?
  public let deadline: TurnDeadline?
  public let isOnline: Bool
  public let stage: ClientMatchStage
  public let opponentUserId: UUID?
  public let opponentIsComputer: Bool
  public let opponentComputerDifficulty: ComputerMatchDifficulty?
  public let series: VisibleRematchSeries?
  public let opponentReportCard: PlayerReportCard?
  public let opponentStageLook: StageLook?
  public let electionBanner: ClientMatchElectionBanner?

  public init(
    visibleState: PlayerVisibleMatchState,
    rules: RuleSet = .standardOffline,
    opponentLook: CandidateLook,
    opponentName: String,
    yourUsername: String? = nil,
    opponentUsername: String? = nil,
    deadline: TurnDeadline? = nil,
    isOnline: Bool = false,
    stage: ClientMatchStage = ClientMatchStage(),
    opponentUserId: UUID? = nil,
    opponentIsComputer: Bool = false,
    opponentComputerDifficulty: ComputerMatchDifficulty? = nil,
    series: VisibleRematchSeries? = nil,
    opponentReportCard: PlayerReportCard? = nil,
    opponentStageLook: StageLook? = nil,
    electionBanner: ClientMatchElectionBanner? = nil
  ) {
    self.visibleState = visibleState
    self.rules = rules
    self.opponentLook = opponentLook
    self.opponentName = opponentName
    self.yourUsername = yourUsername
    self.opponentUsername = opponentUsername
    self.deadline = deadline
    self.isOnline = isOnline
    self.stage = stage
    self.opponentUserId = opponentUserId
    self.opponentIsComputer = opponentIsComputer
    self.opponentComputerDifficulty = opponentComputerDifficulty
    self.series = series
    self.opponentReportCard = opponentReportCard
    self.opponentStageLook = opponentStageLook
    self.electionBanner = electionBanner
  }
}

public nonisolated struct QueueProgress: Sendable, Equatable {
  public let waitedMs: Int
  public let ratingBracket: Int
  public let hold: ClientQueueHoldReason?
  public let computerOffer: ClientComputerOffer?

  public init(
    waitedMs: Int,
    ratingBracket: Int,
    hold: ClientQueueHoldReason? = nil,
    computerOffer: ClientComputerOffer? = nil
  ) {
    self.waitedMs = waitedMs
    self.ratingBracket = ratingBracket
    self.hold = hold
    self.computerOffer = computerOffer
  }
}

/// The final result. It outranks the board's phase, which never finishes when a match is forfeited.
public nonisolated struct MatchEnding: Sendable, Equatable {
  public let outcome: VisibleMatchOutcome
  public let endReason: MatchEndReason?
  public let yourTotalHalfPoints: Int
  public let opponentTotalHalfPoints: Int
  /// Replaces the standard result subtitle when the ending needs explaining, such as a forfeit.
  public let summaryMessage: String?
  /// Rating change committed for this online match, or `nil` for offline / unrated matches.
  public let yourRating: ClientRatingChange?
  /// Player's lifetime best Elo captured before applying `yourRating`, used to detect a new career best.
  public let previousLifetimeBestElo: Int?
  public let series: VisibleRematchSeries?
  public let rematchWindowMs: Int?
  public let opponentIsComputer: Bool
  public let electionResult: ClientMatchElectionResult?

  public init(
    outcome: VisibleMatchOutcome,
    endReason: MatchEndReason? = nil,
    yourTotalHalfPoints: Int,
    opponentTotalHalfPoints: Int,
    summaryMessage: String? = nil,
    yourRating: ClientRatingChange? = nil,
    previousLifetimeBestElo: Int? = nil,
    series: VisibleRematchSeries? = nil,
    rematchWindowMs: Int? = nil,
    opponentIsComputer: Bool = false,
    electionResult: ClientMatchElectionResult? = nil
  ) {
    self.outcome = outcome
    self.endReason = endReason
    self.yourTotalHalfPoints = yourTotalHalfPoints
    self.opponentTotalHalfPoints = opponentTotalHalfPoints
    self.summaryMessage = summaryMessage
    self.yourRating = yourRating
    self.previousLifetimeBestElo = previousLifetimeBestElo
    self.series = series
    self.rematchWindowMs = rematchWindowMs
    self.opponentIsComputer = opponentIsComputer
    self.electionResult = electionResult
  }
}

/// Why a driver refused a move. Always shown to the player.
public nonisolated enum MoveProblem: Sendable, Equatable {
  case staleTurn
  case alreadySubmitted
  case outOfWindow
  case matchFinished
  case alreadyInMatch
  /// The payload is player-facing text.
  case transportError(String)
}

public nonisolated enum LinkStatus: Sendable, Equatable {
  case idle
  case connecting
  case live
  case reconnecting
  /// The link will not retry by itself. The payload is player-facing text.
  case stopped(String)
}

public nonisolated enum MatchUpdate: Sendable, Equatable {
  case searching(QueueProgress)
  case started(MatchBoard)
  /// Replaces the whole board, for example after a reconnect.
  case synced(MatchBoard)
  case moveLocked(turnIndex: Int)
  case opponentLocked(turnIndex: Int)
  case opponentPresence(isConnected: Bool)
  case resolved(VisibleTurnResolution, MatchBoard)
  /// Follows the last `resolved` or `synced` of every match, and may arrive alone on a forfeit.
  case finished(MatchEnding)
  case rematchOffer(ClientRematchOffer)
  case rematchUnavailable(ClientRematchUnavailableReason)
  case rejected(MoveProblem)
  case link(LinkStatus)
}

/// Runs one match at a time for `MatchFlowModel`, whether against the computer or over a network.
///
/// After `leave()` a driver may report its link going idle, then sends nothing until the next
/// `begin(_:)`; a late update would pull the player back out of Home.
@MainActor
public protocol MatchDriving: AnyObject {
  /// Registers the single receiver of updates, replacing any earlier one.
  func attach(_ sink: @escaping @MainActor (MatchUpdate) -> Void)
  func begin(_ request: MatchRequest)
  func submit(turnIndex: Int, ideology: Ideology)
  func leave()
}
