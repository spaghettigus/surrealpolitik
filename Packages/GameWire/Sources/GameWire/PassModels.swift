import Foundation
import GameCore

/// Wire representation of one season's Content Pass entitlement and earned points.
public struct WirePassEntitlement: Codable, Hashable, Sendable {
  public let seasonId: String
  public let ownsPass: Bool
  public let ownsCompletion: Bool
  public let earnedPoints: Int
  public let purchasedAt: Date?
  public let completedAt: Date?

  public init(
    seasonId: String,
    ownsPass: Bool,
    ownsCompletion: Bool,
    earnedPoints: Int,
    purchasedAt: Date? = nil,
    completedAt: Date? = nil
  ) {
    self.seasonId = seasonId
    self.ownsPass = ownsPass
    self.ownsCompletion = ownsCompletion
    self.earnedPoints = max(0, earnedPoints)
    self.purchasedAt = purchasedAt.map(WireJSON.truncateToWholeSecond)
    self.completedAt = completedAt.map(WireJSON.truncateToWholeSecond)
  }

  public var coreEntitlement: PassEntitlement {
    PassEntitlement(
      seasonId: seasonId,
      ownsPass: ownsPass,
      ownsCompletion: ownsCompletion,
      earnedPoints: earnedPoints
    )
  }
}

/// Response from `GET /v1/passes`, `PUT /v1/passes/active`, and `POST /v1/purchases/verify`.
public struct PassStatusResponse: Codable, Hashable, Sendable {
  public let activeSeasonId: String
  public let selectedActivePassId: String
  public let purchasesEnabled: Bool
  public let entitlements: [WirePassEntitlement]

  public init(
    activeSeasonId: String,
    selectedActivePassId: String,
    purchasesEnabled: Bool,
    entitlements: [WirePassEntitlement]
  ) {
    self.activeSeasonId = activeSeasonId
    self.selectedActivePassId = selectedActivePassId
    self.purchasesEnabled = purchasesEnabled
    self.entitlements = entitlements
  }
}

/// Request body for `PUT /v1/passes/active`.
public struct SetActivePassRequest: Codable, Hashable, Sendable {
  public let seasonId: String

  public init(seasonId: String) {
    self.seasonId = seasonId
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
