import Foundation
import GameCore

/// Wire representation of one season's Dual-Track Election Pass entitlement, earned EXP,
/// explicit claimed stage ledgers, and server-driven Vault Special offer window.
public struct WirePassEntitlement: Codable, Hashable, Sendable {
  public let seasonId: String
  public let ownsPass: Bool
  public let ownsCompletion: Bool
  public let earnedPoints: Int
  public let purchasedAt: Date?
  public let completedAt: Date?
  public let claimedFreeLevels: [Int]?
  public let claimedPaidLevels: [Int]?
  public let offerState: PassSeasonOfferState?
  public let specialOfferEndsAt: Date?
  public let dailyBonusClaimedToday: Bool?

  public init(
    seasonId: String,
    ownsPass: Bool,
    ownsCompletion: Bool,
    earnedPoints: Int,
    purchasedAt: Date? = nil,
    completedAt: Date? = nil,
    claimedFreeLevels: [Int]? = nil,
    claimedPaidLevels: [Int]? = nil,
    offerState: PassSeasonOfferState? = nil,
    specialOfferEndsAt: Date? = nil,
    dailyBonusClaimedToday: Bool? = nil
  ) {
    self.seasonId = seasonId
    self.ownsPass = ownsPass
    self.ownsCompletion = ownsCompletion
    self.earnedPoints = max(0, earnedPoints)
    self.purchasedAt = purchasedAt.map(WireJSON.truncateToWholeSecond)
    self.completedAt = completedAt.map(WireJSON.truncateToWholeSecond)
    if let claimedFreeLevels, !claimedFreeLevels.isEmpty {
      self.claimedFreeLevels = Array(Set(claimedFreeLevels)).sorted()
    } else {
      self.claimedFreeLevels = nil
    }
    if let claimedPaidLevels, !claimedPaidLevels.isEmpty {
      self.claimedPaidLevels = Array(Set(claimedPaidLevels)).sorted()
    } else {
      self.claimedPaidLevels = nil
    }
    self.offerState = offerState == .active ? nil : offerState
    self.specialOfferEndsAt = specialOfferEndsAt.map(WireJSON.truncateToWholeSecond)
    self.dailyBonusClaimedToday = dailyBonusClaimedToday == true ? true : nil
  }

  public var coreEntitlement: PassEntitlement {
    PassEntitlement(
      seasonId: seasonId,
      ownsPass: ownsPass,
      ownsCompletion: ownsCompletion,
      earnedPoints: earnedPoints,
      claimedFreeLevels: Set(claimedFreeLevels ?? []),
      claimedPaidLevels: Set(claimedPaidLevels ?? []),
      offerState: offerState ?? .active,
      specialOfferEndsAt: specialOfferEndsAt,
      dailyBonusClaimedToday: dailyBonusClaimedToday ?? false
    )
  }
}

/// Response from `GET /v1/passes`, `PUT /v1/passes/active`, `POST /v1/passes/:seasonId/claim`,
/// and `POST /v1/purchases/verify`.
public struct PassStatusResponse: Codable, Hashable, Sendable {
  public let activeSeasonId: String
  public let selectedActivePassId: String
  public let purchasesEnabled: Bool
  public let entitlements: [WirePassEntitlement]
  /// Printing Press Object Mastery debate counts keyed by `"<slot>:<itemId>"` or `"stage:<themeId>"`.
  public let itemMastery: [String: Int]?

  public init(
    activeSeasonId: String,
    selectedActivePassId: String,
    purchasesEnabled: Bool,
    entitlements: [WirePassEntitlement],
    itemMastery: [String: Int]? = nil
  ) {
    self.activeSeasonId = activeSeasonId
    self.selectedActivePassId = selectedActivePassId
    self.purchasesEnabled = purchasesEnabled
    self.entitlements = entitlements
    self.itemMastery = itemMastery?.isEmpty == true ? nil : itemMastery
  }
}

/// Request body for `PUT /v1/passes/active`.
public struct SetActivePassRequest: Codable, Hashable, Sendable {
  public let seasonId: String

  public init(seasonId: String) {
    self.seasonId = seasonId
  }
}

/// Request body for `POST /v1/passes/:seasonId/claim`.
/// Either specify `claimAll: true` to claim every eligible Free & Paid stage, or specify both
/// `track` and `level` (`1...20`) for a single wax-seal claim ceremony.
public struct ClaimPassRewardsRequest: Codable, Hashable, Sendable {
  public let track: PassTrackKind?
  public let level: Int?
  public let claimAll: Bool

  public init(
    track: PassTrackKind? = nil,
    level: Int? = nil,
    claimAll: Bool = false
  ) {
    self.track = track
    self.level = level
    self.claimAll = claimAll
  }
}

/// Request body for `POST /v1/purchases/verify` (StoreKit 2 signed JWS transaction).
public struct VerifyPurchaseRequest: Codable, Hashable, Sendable, CustomStringConvertible,
  CustomDebugStringConvertible
{
  public let signedTransactionInfo: String

  public init(signedTransactionInfo: String) {
    self.signedTransactionInfo = signedTransactionInfo
  }

  public var description: String {
    "VerifyPurchaseRequest(signedTransactionInfo: <redacted>)"
  }

  public var debugDescription: String { description }
}
