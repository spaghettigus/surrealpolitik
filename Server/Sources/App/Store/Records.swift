import Foundation
import GameCore
import GameWire

/// Persisted origin of a match (`matches.match_origin`).
public enum MatchOrigin: Int, Codable, Hashable, Sendable {
  case publicQueue = 0
  case friendMatch = 1
  case computerFallback = 2
}

/// Persisted election context of a match (`matches.election_context`).
public enum PersistedElectionContext: Int, Codable, Hashable, Sendable {
  case computerFallback = 0
  case generalElection = 1
  case partyPrimary = 2
  case friendSalonExhibition = 3

  public func wireContext(origin: MatchOrigin) -> WireMatchElectionContext {
    switch self {
    case .computerFallback:
      return .computerFallback
    case .friendSalonExhibition:
      return .friendSalonExhibition
    case .partyPrimary:
      return origin == .friendMatch ? .friendMatch : .partyPrimary
    case .generalElection:
      return origin == .friendMatch ? .friendMatch : .generalElection
    }
  }

  public func coreKind(origin: MatchOrigin) -> MatchElectionKind {
    switch origin {
    case .computerFallback:
      return .computerFallback
    case .friendMatch:
      return .friendMatch
    case .publicQueue:
      switch self {
      case .generalElection: return .generalElection
      case .partyPrimary: return .partyPrimary
      case .computerFallback, .friendSalonExhibition: return .computerFallback
      }
    }
  }
}

public struct NewMatchPlayer: Sendable {
  public var userId: UUID?
  public var computerDifficulty: ComputerMatchDifficulty?
  /// May hold all seven categories; only the scheduled ones are stored.
  public var bases: CategoryBaseProfile
  public var look: CandidateLook?
  public var stageLook: StageLook?
  /// Rating used for pairing.
  public var eloBefore: Int?
  /// Stage name shown to both players on `WireMatchSetup`.
  public var username: String?
  public var partyId: String?
  /// May hold all seven categories; only the scheduled ones are stored.
  public var partyBases: CategoryBaseProfile?

  public init(
    userId: UUID?, bases: CategoryBaseProfile, look: CandidateLook?, eloBefore: Int?,
    username: String? = nil, stageLook: StageLook? = nil,
    computerDifficulty: ComputerMatchDifficulty? = nil,
    partyId: String? = nil,
    partyBases: CategoryBaseProfile? = nil
  ) {
    self.userId = userId
    self.computerDifficulty = computerDifficulty
    self.bases = bases
    self.look = look
    self.stageLook = stageLook
    self.eloBefore = eloBefore
    self.username = username
    self.partyId = partyId
    self.partyBases = partyBases
  }
}

public struct NewMatchInput: Sendable {
  public var matchId: UUID
  public var ownerInstance: UUID
  public var rules: RuleSet
  public var schedule: TopicSchedule
  public var playerOne: NewMatchPlayer
  public var playerTwo: NewMatchPlayer
  /// Server-chosen 50/50 Home/Away host seat (persisted so reconnects never re-flip).
  public var stageHostSeat: PlayerSeat?
  public var seriesId: UUID?
  public var seriesGame: Int
  public var stakesMultiplier: Int
  public var isComputerMatch: Bool
  public var matchOrigin: MatchOrigin
  public var electionContext: PersistedElectionContext
  public var friendEfficiencyBps: Int
  public var standingsSnapshotId: Int64?
  public var p1PartyMultRank: Int?
  public var p2PartyMultRank: Int?
  /// Delay before turn 0 opens.
  public var introMs: Int
  /// Delay before every later turn opens.
  public var revealMs: Int
  public var graceMs: Int

  public init(
    matchId: UUID, ownerInstance: UUID, rules: RuleSet, schedule: TopicSchedule,
    playerOne: NewMatchPlayer, playerTwo: NewMatchPlayer,
    stageHostSeat: PlayerSeat? = nil,
    seriesId: UUID? = nil,
    seriesGame: Int = 1,
    stakesMultiplier: Int = 1,
    isComputerMatch: Bool = false,
    matchOrigin: MatchOrigin? = nil,
    electionContext: PersistedElectionContext? = nil,
    friendEfficiencyBps: Int = 10_000,
    standingsSnapshotId: Int64? = nil,
    p1PartyMultRank: Int? = nil,
    p2PartyMultRank: Int? = nil,
    introMs: Int = 6_000, revealMs: Int = 4_000, graceMs: Int = 750
  ) {
    self.matchId = matchId
    self.ownerInstance = ownerInstance
    self.rules = rules
    self.schedule = schedule
    self.playerOne = playerOne
    self.playerTwo = playerTwo
    self.stageHostSeat = stageHostSeat
    self.seriesId = seriesId
    self.seriesGame = seriesGame
    self.stakesMultiplier = stakesMultiplier
    self.isComputerMatch = isComputerMatch
    let resolvedOrigin = matchOrigin ?? (isComputerMatch ? .computerFallback : .publicQueue)
    self.matchOrigin = resolvedOrigin
    if let electionContext {
      self.electionContext = electionContext
    } else if isComputerMatch || resolvedOrigin == .computerFallback {
      self.electionContext = .computerFallback
    } else if resolvedOrigin == .friendMatch && friendEfficiencyBps <= 0 {
      self.electionContext = .friendSalonExhibition
    } else if let p1Party = playerOne.partyId, let p2Party = playerTwo.partyId, p1Party == p2Party {
      self.electionContext = .partyPrimary
    } else {
      self.electionContext = .generalElection
    }
    self.friendEfficiencyBps = friendEfficiencyBps
    self.standingsSnapshotId = standingsSnapshotId
    self.p1PartyMultRank = p1PartyMultRank
    self.p2PartyMultRank = p2PartyMultRank
    self.introMs = introMs
    self.revealMs = revealMs
    self.graceMs = graceMs
  }
}

public struct CreatedMatchRecord: Sendable {
  public let matchId: UUID
  public let seasonId: String
  public let roomEpoch: Int
  public let txnNow: Date
  public let openedAt: Date
  public let deadlineAt: Date
  /// The pruned profiles. A room must build its `MatchState` from these to match a rebuild.
  public let p1Bases: CategoryBaseProfile
  public let p2Bases: CategoryBaseProfile
  public let p1PartyId: String?
  public let p2PartyId: String?
  public let p1PartyBases: CategoryBaseProfile?
  public let p2PartyBases: CategoryBaseProfile?
  public let p1ElectionBanner: WireMatchElectionBanner?
  public let p2ElectionBanner: WireMatchElectionBanner?

  public init(
    matchId: UUID, seasonId: String, roomEpoch: Int, txnNow: Date, openedAt: Date,
    deadlineAt: Date, p1Bases: CategoryBaseProfile, p2Bases: CategoryBaseProfile,
    p1PartyId: String? = nil, p2PartyId: String? = nil,
    p1PartyBases: CategoryBaseProfile? = nil, p2PartyBases: CategoryBaseProfile? = nil,
    p1ElectionBanner: WireMatchElectionBanner? = nil,
    p2ElectionBanner: WireMatchElectionBanner? = nil
  ) {
    self.matchId = matchId
    self.seasonId = seasonId
    self.roomEpoch = roomEpoch
    self.txnNow = txnNow
    self.openedAt = openedAt
    self.deadlineAt = deadlineAt
    self.p1Bases = p1Bases
    self.p2Bases = p2Bases
    self.p1PartyId = p1PartyId
    self.p2PartyId = p2PartyId
    self.p1PartyBases = p1PartyBases
    self.p2PartyBases = p2PartyBases
    self.p1ElectionBanner = p1ElectionBanner
    self.p2ElectionBanner = p2ElectionBanner
  }
}

public enum PersistedMatchStatus: Sendable {
  case inProgress
  case finished
  /// Ended by the store because it could not be rebuilt. It has no outcome or end reason, and
  /// ratings and season records must leave it out.
  case voided
}

public struct PersistedMatchPlayer: Sendable, Equatable {
  public var seat: PlayerSeat
  public var userId: UUID?
  public var computerDifficulty: ComputerMatchDifficulty?
  public var isActive: Bool
  public var bases: CategoryBaseProfile?
  public var look: CandidateLook?
  public var stageLook: StageLook?
  public var halfPoints: Int
  public var eloBefore: Int?
  public var eloAfter: Int?
  public var username: String?
  public var partyId: String?
  public var partyBases: CategoryBaseProfile?
  public var partyVotesDelta: Int?
  public var seasonPartyVotesTotal: Int?
  public var seasonEffectiveVotes: Int?

  public init(
    seat: PlayerSeat, userId: UUID?, isActive: Bool, bases: CategoryBaseProfile?,
    look: CandidateLook?, halfPoints: Int, eloBefore: Int?, eloAfter: Int? = nil,
    username: String? = nil, stageLook: StageLook? = nil,
    computerDifficulty: ComputerMatchDifficulty? = nil,
    partyId: String? = nil,
    partyBases: CategoryBaseProfile? = nil,
    partyVotesDelta: Int? = nil,
    seasonPartyVotesTotal: Int? = nil,
    seasonEffectiveVotes: Int? = nil
  ) {
    self.seat = seat
    self.userId = userId
    self.computerDifficulty = computerDifficulty
    self.isActive = isActive
    self.bases = bases
    self.look = look
    self.stageLook = stageLook
    self.halfPoints = halfPoints
    self.eloBefore = eloBefore
    self.eloAfter = eloAfter
    self.username = username
    self.partyId = partyId
    self.partyBases = partyBases
    self.partyVotesDelta = partyVotesDelta
    self.seasonPartyVotesTotal = seasonPartyVotesTotal
    self.seasonEffectiveVotes = seasonEffectiveVotes
  }
}

public struct PersistedTurnResult: Sendable, Equatable {
  public var resolvedAt: Date
  public var p1DeltaHalfPoints: Int
  public var p2DeltaHalfPoints: Int
  public var p1TotalHalfPoints: Int
  public var p2TotalHalfPoints: Int
  public var p1AnchorAfter: Ideology
  public var p2AnchorAfter: Ideology
}

public struct PersistedMatchTurn: Sendable, Equatable {
  public var turnIndex: Int
  public var isSuddenDeath: Bool
  public var category: TopicCategory
  public var promptId: String?
  public var openedEpoch: Int
  public var openedAt: Date
  public var deadlineAt: Date
  public var p1Move: Ideology?
  public var p2Move: Ideology?
  public var p1IsAutoPick: Bool
  public var p2IsAutoPick: Bool
  public var p1LatencyMs: Int?
  public var p2LatencyMs: Int?
  /// `nil` while the turn is open.
  public var result: PersistedTurnResult?

  public init(
    turnIndex: Int, isSuddenDeath: Bool, category: TopicCategory, promptId: String?,
    openedEpoch: Int, openedAt: Date, deadlineAt: Date,
    p1Move: Ideology?, p2Move: Ideology?,
    p1IsAutoPick: Bool = false, p2IsAutoPick: Bool = false,
    p1LatencyMs: Int?, p2LatencyMs: Int?, result: PersistedTurnResult?
  ) {
    self.turnIndex = turnIndex
    self.isSuddenDeath = isSuddenDeath
    self.category = category
    self.promptId = promptId
    self.openedEpoch = openedEpoch
    self.openedAt = openedAt
    self.deadlineAt = deadlineAt
    self.p1Move = p1Move
    self.p2Move = p2Move
    self.p1IsAutoPick = p1IsAutoPick
    self.p2IsAutoPick = p2IsAutoPick
    self.p1LatencyMs = p1LatencyMs
    self.p2LatencyMs = p2LatencyMs
    self.result = result
  }
}

public struct PersistedMatchBundle: Sendable, Equatable {
  public var matchId: UUID
  public var seasonId: String
  public var status: PersistedMatchStatus
  public var roomEpoch: Int
  public var ownerInstance: UUID
  public var rules: RuleSet
  public var schedule: TopicSchedule
  public var revealMs: Int
  public var graceMs: Int
  public var stageHostSeat: PlayerSeat?
  public var seriesId: UUID?
  public var seriesGame: Int
  public var stakesMultiplier: Int
  public var isComputerMatch: Bool
  public var matchOrigin: MatchOrigin
  public var electionContext: PersistedElectionContext
  public var friendEfficiencyBps: Int
  public var p1ElectionBanner: WireMatchElectionBanner?
  public var p2ElectionBanner: WireMatchElectionBanner?
  public var seriesState: RematchSeriesState?
  public var outcome: MatchOutcome?
  public var endReason: MatchEndReason?
  public var players: [PersistedMatchPlayer]
  public var turns: [PersistedMatchTurn]
  public var startedAt: Date?

  public init(
    matchId: UUID, seasonId: String, status: PersistedMatchStatus, roomEpoch: Int,
    ownerInstance: UUID, rules: RuleSet, schedule: TopicSchedule, revealMs: Int, graceMs: Int,
    stageHostSeat: PlayerSeat?,
    seriesId: UUID? = nil, seriesGame: Int = 1, stakesMultiplier: Int = 1,
    isComputerMatch: Bool = false,
    matchOrigin: MatchOrigin = .publicQueue,
    electionContext: PersistedElectionContext = .generalElection,
    friendEfficiencyBps: Int = 10_000,
    p1ElectionBanner: WireMatchElectionBanner? = nil,
    p2ElectionBanner: WireMatchElectionBanner? = nil,
    seriesState: RematchSeriesState? = nil,
    outcome: MatchOutcome?, endReason: MatchEndReason?,
    players: [PersistedMatchPlayer], turns: [PersistedMatchTurn],
    startedAt: Date? = nil
  ) {
    self.matchId = matchId
    self.seasonId = seasonId
    self.status = status
    self.roomEpoch = roomEpoch
    self.ownerInstance = ownerInstance
    self.rules = rules
    self.schedule = schedule
    self.revealMs = revealMs
    self.graceMs = graceMs
    self.stageHostSeat = stageHostSeat
    self.seriesId = seriesId
    self.seriesGame = seriesGame
    self.stakesMultiplier = stakesMultiplier
    self.isComputerMatch = isComputerMatch
    self.matchOrigin = matchOrigin
    self.electionContext = electionContext
    self.friendEfficiencyBps = friendEfficiencyBps
    self.p1ElectionBanner = p1ElectionBanner
    self.p2ElectionBanner = p2ElectionBanner
    self.seriesState = seriesState
    self.outcome = outcome
    self.endReason = endReason
    self.players = players
    self.turns = turns
    self.startedAt = startedAt
  }
}

public struct FirstPickWrite: Sendable {
  public var matchId: UUID
  public var roomEpoch: Int
  public var turnIndex: Int
  public var seat: PlayerSeat
  public var move: Ideology
  public var latencyMs: Int?

  public init(
    matchId: UUID, roomEpoch: Int, turnIndex: Int, seat: PlayerSeat, move: Ideology,
    latencyMs: Int?
  ) {
    self.matchId = matchId
    self.roomEpoch = roomEpoch
    self.turnIndex = turnIndex
    self.seat = seat
    self.move = move
    self.latencyMs = latencyMs
  }
}

public struct NextTurnInput: Sendable {
  public var turnIndex: Int
  public var isSuddenDeath: Bool
  public var category: TopicCategory
  public var promptId: String?
  /// Delay before the turn opens: the last turn's reveal, or the intro for turn 0.
  public var revealMs: Int
  public var graceMs: Int
  public var turnTimeLimitMs: Int

  public init(
    turnIndex: Int, isSuddenDeath: Bool, category: TopicCategory, promptId: String?,
    revealMs: Int, graceMs: Int, turnTimeLimitMs: Int
  ) {
    self.turnIndex = turnIndex
    self.isSuddenDeath = isSuddenDeath
    self.category = category
    self.promptId = promptId
    self.revealMs = revealMs
    self.graceMs = graceMs
    self.turnTimeLimitMs = turnTimeLimitMs
  }

  /// The turn `state` is waiting on, or `nil` once the match has finished.
  public init?(state: MatchState, revealMs: Int, graceMs: Int, turnTimeLimitMs: Int) {
    guard case .awaitingMoves(let turnIndex, let isSuddenDeath) = state.phase else { return nil }
    self.init(
      turnIndex: turnIndex, isSuddenDeath: isSuddenDeath, category: state.currentCategory,
      promptId: state.currentPrompt?.id, revealMs: revealMs, graceMs: graceMs,
      turnTimeLimitMs: turnTimeLimitMs)
  }

  /// From the turn opening to its deadline.
  var windowMs: Int { turnTimeLimitMs + graceMs }
}

public struct MatchFinishInput: Sendable {
  public var outcome: MatchOutcome
  public var endReason: MatchEndReason

  public init(outcome: MatchOutcome, endReason: MatchEndReason) {
    self.outcome = outcome
    self.endReason = endReason
  }
}

public struct TurnResolutionWrite: Sendable {
  public enum Continuation: Sendable {
    case nextTurn(NextTurnInput)
    case finish(MatchFinishInput)
  }

  public var matchId: UUID
  public var roomEpoch: Int
  public var resolution: TurnResolution
  public var p1LatencyMs: Int?
  public var p2LatencyMs: Int?
  public var continuation: Continuation

  public init(
    matchId: UUID, roomEpoch: Int, resolution: TurnResolution, p1LatencyMs: Int?,
    p2LatencyMs: Int?, continuation: Continuation
  ) {
    self.matchId = matchId
    self.roomEpoch = roomEpoch
    self.resolution = resolution
    self.p1LatencyMs = p1LatencyMs
    self.p2LatencyMs = p2LatencyMs
    self.continuation = continuation
  }
}

public struct TurnResolutionReceipt: Sendable {
  public let txnNow: Date
  /// Both `nil` when the match finished.
  public let nextOpenedAt: Date?
  public let nextDeadlineAt: Date?
  public let ratingChanges: MatchRatingChanges?

  public init(
    txnNow: Date,
    nextOpenedAt: Date?,
    nextDeadlineAt: Date?,
    ratingChanges: MatchRatingChanges? = nil
  ) {
    self.txnNow = txnNow
    self.nextOpenedAt = nextOpenedAt
    self.nextDeadlineAt = nextDeadlineAt
    self.ratingChanges = ratingChanges
  }
}

public struct QuitForfeitWrite: Sendable {
  public var matchId: UUID
  public var roomEpoch: Int
  public var quitter: PlayerSeat

  public init(matchId: UUID, roomEpoch: Int, quitter: PlayerSeat) {
    self.matchId = matchId
    self.roomEpoch = roomEpoch
    self.quitter = quitter
  }
}

public struct TakeoverResult: Sendable {
  public let bundle: PersistedMatchBundle
  public let newEpoch: Int
  public let rebuiltState: MatchState
  public let openTurnOpenedAt: Date
  public let openTurnDeadlineAt: Date
  public let txnNow: Date
}

public struct UserQueueInfo: Sendable, Equatable {
  public let username: String?
  public let consentVersion: Int?
  public let consentAt: Date?
  public let rating: Int
  public let seasonComputerNetGain: Int
  public let cooldownRemainingSeconds: Int?
  public let blockedUserIds: Set<UUID>
  public let activeSeasonPartyId: String?
  public let requiresExplicitPartySelection: Bool

  public init(
    username: String?,
    consentVersion: Int?,
    consentAt: Date? = nil,
    rating: Int,
    seasonComputerNetGain: Int = 0,
    cooldownRemainingSeconds: Int? = nil,
    blockedUserIds: Set<UUID> = [],
    activeSeasonPartyId: String? = nil,
    requiresExplicitPartySelection: Bool = false
  ) {
    self.username = username
    self.consentVersion = consentVersion
    self.consentAt = consentAt
    self.rating = rating
    self.seasonComputerNetGain = seasonComputerNetGain
    self.cooldownRemainingSeconds = cooldownRemainingSeconds
    self.blockedUserIds = blockedUserIds
    self.activeSeasonPartyId = activeSeasonPartyId
    self.requiresExplicitPartySelection = requiresExplicitPartySelection
  }
}

public struct AppleSignInResult: Sendable, Equatable {
  public let userId: UUID
  public let expiresAt: Date

  public init(userId: UUID, expiresAt: Date) {
    self.userId = userId
    self.expiresAt = expiresAt
  }
}

public enum SeasonRolloverOutcome: Sendable, Equatable {
  /// No ended season is waiting to be closed.
  case nothingToDo
  /// The season has ended but some of its matches have not.
  case waitingOnMatches(seasonId: String, remaining: Int)
  case completed(seasonId: String, rankedCount: Int)
}

public enum UserDeletionOutcome: Sendable, Equatable {
  case deleted(revocationId: UUID?)
  case notFound
}

public struct AppleRevocationRecord: Sendable, Equatable {
  public let id: UUID
  public let encryptedRefreshToken: Data
  public let tokenKeyVersion: Int16
  public let attempts: Int
  public let nextAttemptAt: Date

  public init(
    id: UUID,
    encryptedRefreshToken: Data,
    tokenKeyVersion: Int16,
    attempts: Int,
    nextAttemptAt: Date
  ) {
    self.id = id
    self.encryptedRefreshToken = encryptedRefreshToken
    self.tokenKeyVersion = tokenKeyVersion
    self.attempts = attempts
    self.nextAttemptAt = nextAttemptAt
  }
}

public struct DeadLetterRevocationRecord: Sendable, Equatable {
  public let id: UUID
  public let attempts: Int
  public let deadLetteredAt: Date
  public let reason: String?
  public let createdAt: Date

  public init(
    id: UUID,
    attempts: Int,
    deadLetteredAt: Date,
    reason: String?,
    createdAt: Date
  ) {
    self.id = id
    self.attempts = attempts
    self.deadLetteredAt = deadLetteredAt
    self.reason = reason
    self.createdAt = createdAt
  }
}

public struct ModerationReportRecord: Sendable, Equatable {
  public let id: UUID
  public let reporterUserId: UUID?
  public let reportedUserId: UUID?
  public let reportedUsernameSnapshot: String?
  public let reportedSubjectHMACHex: String?
  public let reason: String
  public let details: String?
  public let createdAt: Date
  public let anonymizedAt: Date?

  public init(
    id: UUID,
    reporterUserId: UUID?,
    reportedUserId: UUID?,
    reportedUsernameSnapshot: String?,
    reportedSubjectHMACHex: String?,
    reason: String,
    details: String?,
    createdAt: Date,
    anonymizedAt: Date?
  ) {
    self.id = id
    self.reporterUserId = reporterUserId
    self.reportedUserId = reportedUserId
    self.reportedUsernameSnapshot = reportedUsernameSnapshot
    self.reportedSubjectHMACHex = reportedSubjectHMACHex
    self.reason = reason
    self.details = details
    self.createdAt = createdAt
    self.anonymizedAt = anonymizedAt
  }
}

public struct UserPassRecord: Sendable, Equatable {
  public let seasonId: String
  public let ownsPass: Bool
  public let ownsCompletion: Bool
  public let earnedPoints: Int
  public let purchasedAt: Date?
  public let completedAt: Date?
  public let claimedFreeLevels: Set<Int>
  public let claimedPaidLevels: Set<Int>
  public let offerState: PassSeasonOfferState
  public let specialOfferEndsAt: Date?
  public let dailyBonusClaimedToday: Bool

  public init(
    seasonId: String,
    ownsPass: Bool,
    ownsCompletion: Bool,
    earnedPoints: Int,
    purchasedAt: Date? = nil,
    completedAt: Date? = nil,
    claimedFreeLevels: Set<Int> = [],
    claimedPaidLevels: Set<Int> = [],
    offerState: PassSeasonOfferState = .active,
    specialOfferEndsAt: Date? = nil,
    dailyBonusClaimedToday: Bool = false
  ) {
    self.seasonId = seasonId
    self.ownsPass = ownsPass
    self.ownsCompletion = ownsCompletion
    self.earnedPoints = max(0, earnedPoints)
    self.purchasedAt = purchasedAt
    self.completedAt = completedAt
    self.claimedFreeLevels = claimedFreeLevels
    self.claimedPaidLevels = claimedPaidLevels
    self.offerState = offerState
    self.specialOfferEndsAt = specialOfferEndsAt
    self.dailyBonusClaimedToday = dailyBonusClaimedToday
  }

  public var entitlement: PassEntitlement {
    PassEntitlement(
      seasonId: seasonId,
      ownsPass: ownsPass,
      ownsCompletion: ownsCompletion,
      earnedPoints: earnedPoints,
      claimedFreeLevels: claimedFreeLevels,
      claimedPaidLevels: claimedPaidLevels,
      offerState: offerState,
      specialOfferEndsAt: specialOfferEndsAt,
      dailyBonusClaimedToday: dailyBonusClaimedToday
    )
  }
}

public struct UserPassLibrary: Sendable, Equatable {
  public let selectedActivePassId: String?
  public let passes: [UserPassRecord]
  public let itemMastery: [String: Int]

  public init(
    selectedActivePassId: String? = nil,
    passes: [UserPassRecord] = [],
    itemMastery: [String: Int] = [:]
  ) {
    self.selectedActivePassId = selectedActivePassId
    self.passes = passes
    self.itemMastery = itemMastery
  }

  public var entitlementsBySeason: [String: PassEntitlement] {
    var map: [String: PassEntitlement] = [:]
    for pass in passes {
      map[pass.seasonId] = pass.entitlement
    }
    return map
  }

  public func effectiveActivePassId(defaultSeasonId: String = PassCatalog.activeSeasonId) -> String
  {
    if let selected = selectedActivePassId,
      selected == defaultSeasonId
        || passes.contains(where: { $0.seasonId == selected && $0.ownsPass })
    {
      return selected
    }
    return defaultSeasonId
  }
}
