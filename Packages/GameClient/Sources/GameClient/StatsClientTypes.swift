import Foundation
import GameCore
internal import GameWire

// MARK: - Computer Fallback Offer Types

public struct ClientComputerStakeOption: Equatable, Hashable, Sendable {
  public let difficulty: ComputerMatchDifficulty
  public let winDelta: Int
  public let lossDelta: Int

  public init(difficulty: ComputerMatchDifficulty, winDelta: Int, lossDelta: Int) {
    self.difficulty = difficulty
    self.winDelta = winDelta
    self.lossDelta = lossDelta
  }
}

public struct ClientComputerOffer: Equatable, Hashable, Sendable {
  public let options: [ClientComputerStakeOption]
  public let isCapped: Bool
  public let seasonNetGain: Int
  public let seasonCap: Int

  public init(
    options: [ClientComputerStakeOption],
    isCapped: Bool,
    seasonNetGain: Int,
    seasonCap: Int
  ) {
    self.options = options
    self.isCapped = isCapped
    self.seasonNetGain = seasonNetGain
    self.seasonCap = seasonCap
  }
}

// MARK: - Rematch Series Types

public enum ClientRematchStage: Equatable, Hashable, Sendable {
  case opening
  case doubleDown
  case realpolitik
  case unknown(String)

  public var coreStage: RematchStage? {
    switch self {
    case .opening: .opening
    case .doubleDown: .doubleDown
    case .realpolitik: .realpolitik
    case .unknown: nil
    }
  }
}

public enum ClientRematchUnavailableReason: Equatable, Hashable, Sendable {
  case opponentLeft
  case opponentDeclined
  case expired
  case notEligible
  case rateLimited
  case unknown(String)
}

public struct ClientRematchSeries: Equatable, Hashable, Sendable {
  public let seriesId: String
  public let stage: ClientRematchStage
  public let gameNumber: Int
  public let stakesMultiplier: Int
  public let yourWins: Int
  public let opponentWins: Int
  public let draws: Int
  public let nextAvailableStage: ClientRematchStage?

  public init(
    seriesId: String,
    stage: ClientRematchStage,
    gameNumber: Int,
    stakesMultiplier: Int,
    yourWins: Int,
    opponentWins: Int,
    draws: Int,
    nextAvailableStage: ClientRematchStage? = nil
  ) {
    self.seriesId = seriesId
    self.stage = stage
    self.gameNumber = gameNumber
    self.stakesMultiplier = stakesMultiplier
    self.yourWins = yourWins
    self.opponentWins = opponentWins
    self.draws = draws
    self.nextAvailableStage = nextAvailableStage
  }

  public var visibleSeries: VisibleRematchSeries? {
    guard let coreStage = stage.coreStage else { return nil }
    return VisibleRematchSeries(
      seriesId: seriesId,
      stage: coreStage,
      gameNumber: gameNumber,
      stakesMultiplier: stakesMultiplier,
      yourWins: yourWins,
      opponentWins: opponentWins,
      draws: draws,
      nextAvailableStage: nextAvailableStage?.coreStage
    )
  }
}

public struct ClientRematchOffer: Equatable, Hashable, Sendable {
  public let seriesId: String
  public let nextStage: ClientRematchStage
  public let stakesMultiplier: Int
  public let offeredByOpponent: Bool
  public let expiresInMs: Int

  public init(
    seriesId: String,
    nextStage: ClientRematchStage,
    stakesMultiplier: Int,
    offeredByOpponent: Bool,
    expiresInMs: Int
  ) {
    self.seriesId = seriesId
    self.nextStage = nextStage
    self.stakesMultiplier = stakesMultiplier
    self.offeredByOpponent = offeredByOpponent
    self.expiresInMs = expiresInMs
  }
}

// MARK: - Player Stats & Moderation Types

public struct ClientRatingHistoryPoint: Equatable, Hashable, Sendable {
  public let recordedAt: Date
  public let rating: Int
  public let delta: Int
  public let stakesMultiplier: Int

  public init(recordedAt: Date, rating: Int, delta: Int, stakesMultiplier: Int) {
    self.recordedAt = recordedAt
    self.rating = rating
    self.delta = delta
    self.stakesMultiplier = stakesMultiplier
  }
}

public struct ClientYourStats: Equatable, Hashable, Sendable {
  public let summary: YourStatsSummary
  public let ratingHistory: [ClientRatingHistoryPoint]
  public let seasonComputerNetGain: Int
  public let seasonComputerNetGainCap: Int
  public let stageLook: StageLook

  public init(
    summary: YourStatsSummary,
    ratingHistory: [ClientRatingHistoryPoint],
    seasonComputerNetGain: Int,
    seasonComputerNetGainCap: Int,
    stageLook: StageLook
  ) {
    self.summary = summary
    self.ratingHistory = ratingHistory
    self.seasonComputerNetGain = seasonComputerNetGain
    self.seasonComputerNetGainCap = seasonComputerNetGainCap
    self.stageLook = stageLook
  }
}

public struct ClientPlayerProfile: Equatable, Hashable, Sendable {
  public let userId: UUID
  public let username: String?
  public let currentSeasonElo: Int
  public let lifetimeBestElo: Int
  public let look: CandidateLook
  public let stageLook: StageLook
  public let badges: [ClientSeasonBadge]
  public let reportCard: PlayerReportCard
  public let isBlocked: Bool
  public let partyId: String?

  public init(
    userId: UUID,
    username: String?,
    currentSeasonElo: Int,
    lifetimeBestElo: Int,
    look: CandidateLook,
    stageLook: StageLook,
    badges: [ClientSeasonBadge],
    reportCard: PlayerReportCard,
    isBlocked: Bool,
    partyId: String? = nil
  ) {
    self.userId = userId
    self.username = username
    self.currentSeasonElo = currentSeasonElo
    self.lifetimeBestElo = lifetimeBestElo
    self.look = look
    self.stageLook = stageLook
    self.badges = badges
    self.reportCard = reportCard
    self.isBlocked = isBlocked
    self.partyId = partyId
  }
}

public enum ClientReportReason: Equatable, Hashable, Sendable {
  case inappropriateUsername
  case abusiveBehavior
  case cheating
}

// MARK: - Internal Wire Mappings

extension ClientComputerOffer {
  internal init(wire: WireComputerOffer) {
    let mappedOptions: [ClientComputerStakeOption] = wire.options.compactMap { option in
      guard let coreDifficulty = option.difficulty.coreDifficulty else { return nil }
      return ClientComputerStakeOption(
        difficulty: coreDifficulty,
        winDelta: option.winDelta,
        lossDelta: option.lossDelta
      )
    }
    self.init(
      options: mappedOptions,
      isCapped: wire.isCapped,
      seasonNetGain: wire.seasonNetGain,
      seasonCap: wire.seasonCap
    )
  }
}

extension ClientRematchStage {
  internal init(wire: WireRematchStage) {
    switch wire {
    case .opening: self = .opening
    case .doubleDown: self = .doubleDown
    case .realpolitik: self = .realpolitik
    case .unknown(let raw): self = .unknown(raw)
    }
  }
}

extension ClientRematchUnavailableReason {
  internal init(wire: WireRematchUnavailableReason) {
    switch wire {
    case .opponentLeft: self = .opponentLeft
    case .opponentDeclined: self = .opponentDeclined
    case .expired: self = .expired
    case .notEligible: self = .notEligible
    case .rateLimited: self = .rateLimited
    case .unknown(let raw): self = .unknown(raw)
    }
  }
}

extension ClientRematchSeries {
  internal init(wire: WireRematchSeries) {
    self.init(
      seriesId: wire.seriesId,
      stage: ClientRematchStage(wire: wire.stage),
      gameNumber: wire.gameNumber,
      stakesMultiplier: wire.stakesMultiplier,
      yourWins: wire.yourWins,
      opponentWins: wire.opponentWins,
      draws: wire.draws,
      nextAvailableStage: wire.nextAvailableStage.map(ClientRematchStage.init(wire:))
    )
  }
}

extension ClientRematchOffer {
  internal init(wire: RematchOffer) {
    self.init(
      seriesId: wire.seriesId,
      nextStage: ClientRematchStage(wire: wire.nextStage),
      stakesMultiplier: wire.stakesMultiplier,
      offeredByOpponent: wire.offeredByOpponent,
      expiresInMs: wire.expiresInMs
    )
  }
}

extension ClientRatingHistoryPoint {
  internal init(wire: WireRatingHistoryPoint) {
    self.init(
      recordedAt: wire.recordedAt,
      rating: wire.rating,
      delta: wire.delta,
      stakesMultiplier: wire.stakesMultiplier
    )
  }
}

extension ClientYourStats {
  internal init(wire: WireYourStatsResponse) {
    self.init(
      summary: wire.summary,
      ratingHistory: wire.ratingHistory.map(ClientRatingHistoryPoint.init(wire:)),
      seasonComputerNetGain: wire.seasonComputerNetGain,
      seasonComputerNetGainCap: wire.seasonComputerNetGainCap,
      stageLook: wire.stageLook
    )
  }
}

extension ClientPlayerProfile {
  internal init(wire: WirePlayerProfileResponse) {
    self.init(
      userId: wire.userId,
      username: wire.username,
      currentSeasonElo: wire.currentSeasonElo,
      lifetimeBestElo: wire.lifetimeBestElo,
      look: wire.look,
      stageLook: wire.stageLook,
      badges: wire.badges.map(ClientSeasonBadge.init(wire:)),
      reportCard: wire.reportCard.coreReportCard,
      isBlocked: wire.isBlocked,
      partyId: wire.partyId
    )
  }
}

public struct ClientBlockedPlayer: Equatable, Hashable, Sendable {
  public let userId: UUID
  public let username: String?
  public let blockedAt: Date

  public init(userId: UUID, username: String?, blockedAt: Date) {
    self.userId = userId
    self.username = username
    self.blockedAt = blockedAt
  }
}

extension ClientBlockedPlayer {
  internal init(wire: WireBlockedPlayer) {
    self.init(
      userId: wire.userId,
      username: wire.username,
      blockedAt: wire.blockedAt
    )
  }
}

extension ClientReportReason {
  internal var wireReason: WireReportReason {
    switch self {
    case .inappropriateUsername: .inappropriateUsername
    case .abusiveBehavior: .abusiveBehavior
    case .cheating: .cheating
    }
  }
}
