/// Outcome classification for deterministic, server-authoritative Content Pass point awards.
/// Losses count the same as wins; quits/abandons and bot matches earn zero.
public enum MatchPassOutcome: String, Codable, Hashable, Sendable {
  /// Online human debate completed to full resolution (win, loss, or draw — equal credit!).
  case completedHumanMatch
  /// Opponent forfeited after opening turns (>= 2 turns played); remaining player earns full credit.
  case opponentForfeitedAfterOpening
  /// This player forfeited or abandoned the match — always earns 0 to prevent loss-farming.
  case selfForfeitedOrAbandoned
  /// Local bot / practice match — always earns 0 (Pass 2x & progress apply to player matches only).
  case botPractice
}

/// Authoritative definition of one semi-annual Content Pass season (2 seasons per year).
/// Once purchased ($2.99), a Pass NEVER expires; its optional $9.99 Completion is non-consumable.
public struct PassSeasonDefinition: Equatable, Hashable, Codable, Sendable, Identifiable {
  public let id: String
  public let title: String
  public let subtitle: String
  public let passProductId: String
  public let passPriceDisplay: String
  public let completionProductId: String
  public let completionPriceDisplay: String
  public let basePointsPerMatch: Int
  public let passPointsPerMatch: Int
  /// Cumulative points required to reach levels `1...11` (11 entries; Level 11 = 100 Pass games).
  public let levelThresholds: [Int]

  public init(
    id: String,
    title: String,
    subtitle: String,
    passProductId: String,
    passPriceDisplay: String,
    completionProductId: String,
    completionPriceDisplay: String,
    basePointsPerMatch: Int,
    passPointsPerMatch: Int,
    levelThresholds: [Int]
  ) {
    self.id = id
    self.title = title
    self.subtitle = subtitle
    self.passProductId = passProductId
    self.passPriceDisplay = passPriceDisplay
    self.completionProductId = completionProductId
    self.completionPriceDisplay = completionPriceDisplay
    self.basePointsPerMatch = basePointsPerMatch
    self.passPointsPerMatch = passPointsPerMatch
    self.levelThresholds = levelThresholds
  }

  public var maxLevel: Int { levelThresholds.count }
  public var capstonePoints: Int { levelThresholds.last ?? 0 }

  /// Cumulative points required for a 1-indexed level (`1...maxLevel`).
  public func pointsRequired(forLevel level: Int) -> Int? {
    guard level >= 1, level <= levelThresholds.count else { return nil }
    return levelThresholds[level - 1]
  }
}

/// Per-season player entitlement and earned progress (derived ownership — never driftable).
public struct PassEntitlement: Equatable, Hashable, Codable, Sendable {
  public var seasonId: String
  /// Purchased the $2.99 non-expiring Content Pass (unlocks Instant Package + 2x speed + earned tiers).
  public var ownsPass: Bool
  /// Purchased the optional $9.99 non-consumable Pass Completion (unlocks all 11 levels immediately).
  public var ownsCompletion: Bool
  /// Cumulative integer Pass Points earned in this season (matches played before buying still count).
  public var earnedPoints: Int

  public init(
    seasonId: String,
    ownsPass: Bool = false,
    ownsCompletion: Bool = false,
    earnedPoints: Int = 0
  ) {
    self.seasonId = seasonId
    self.ownsPass = ownsPass
    self.ownsCompletion = ownsCompletion
    self.earnedPoints = max(0, earnedPoints)
  }
}

/// Authoritative catalog of semi-annual Content Passes (2 seasons per year).
public enum PassCatalog {
  public static let season1Id = "2027-s1"
  /// The currently running semi-annual Content Pass season for new matches.
  public static let activeSeasonId = season1Id

  /// Season 1 (First half of 2027): 11 earned levels = 10,000 pts = 100 completed online games
  /// for a Pass holder (+100 pts/game with 2x speed; +50 base).
  public static let season1 = PassSeasonDefinition(
    id: season1Id,
    title: "Midnight Grand Opera",
    subtitle: "Season 1 · 2027",
    passProductId: "com.surrealdente.surrealpolitik.pass.2027s1",
    passPriceDisplay: "$2.99",
    completionProductId: "com.surrealdente.surrealpolitik.pass.2027s1.complete",
    completionPriceDisplay: "$9.99",
    basePointsPerMatch: 50,
    passPointsPerMatch: 100,
    levelThresholds: [
      500,  // Level 1  (5 Pass games)
      1100,  // Level 2  (11 Pass games)
      1800,  // Level 3  (18 Pass games)
      2600,  // Level 4  (26 Pass games)
      3500,  // Level 5  (35 Pass games)
      4500,  // Level 6  (45 Pass games)
      5500,  // Level 7  (55 Pass games)
      6600,  // Level 8  (66 Pass games)
      7700,  // Level 9  (77 Pass games)
      8800,  // Level 10 (88 Pass games)
      10000,  // Level 11 (100 Pass games — Capstone!)
    ]
  )

  public static let allSeasons: [PassSeasonDefinition] = [season1]

  public static func season(id: String) -> PassSeasonDefinition? {
    allSeasons.first { $0.id == id }
  }
}

/// Pure-integer Pass progress and derived ownership rules.
/// Strictly isolated from competitive Rating math (zero pay-to-win).
public enum PassProgressEngine {
  /// Points awarded for one match. Losses earn identically to wins; quits and bot matches earn 0.
  public static func pointsAwarded(
    for outcome: MatchPassOutcome,
    ownsPass: Bool,
    season: PassSeasonDefinition = PassCatalog.season1
  ) -> Int {
    switch outcome {
    case .completedHumanMatch, .opponentForfeitedAfterOpening:
      ownsPass ? season.passPointsPerMatch : season.basePointsPerMatch
    case .selfForfeitedOrAbandoned, .botPractice:
      0
    }
  }

  /// Highest earned level (`0...season.maxLevel`) from cumulative points alone.
  public static func reachedLevel(
    forPoints points: Int,
    in season: PassSeasonDefinition = PassCatalog.season1
  ) -> Int {
    var level = 0
    for threshold in season.levelThresholds {
      if points >= threshold {
        level += 1
      } else {
        break
      }
    }
    return level
  }

  /// Effective unlocked level including an optional Pass Completion purchase.
  public static func effectiveLevel(
    for entitlement: PassEntitlement,
    in season: PassSeasonDefinition = PassCatalog.season1
  ) -> Int {
    guard entitlement.ownsPass else { return 0 }
    if entitlement.ownsCompletion {
      return season.maxLevel
    }
    return reachedLevel(forPoints: entitlement.earnedPoints, in: season)
  }

  /// Single derived ownership check used by Wardrobe UI and server queue validation.
  public static func isOwned(
    unlock: CosmeticUnlock,
    entitlements: [String: PassEntitlement]
  ) -> Bool {
    if unlock.isFreeBase {
      return true
    }
    guard let seasonId = unlock.seasonId,
      let entitlement = entitlements[seasonId],
      entitlement.ownsPass
    else {
      return false
    }
    switch unlock.kind {
    case CosmeticUnlock.Kind.passInstant:
      return true
    case CosmeticUnlock.Kind.passLevel:
      guard let requiredLevel = unlock.level,
        let season = PassCatalog.season(id: seasonId)
      else {
        return false
      }
      return effectiveLevel(for: entitlement, in: season) >= requiredLevel
    default:
      return false
    }
  }

  /// The $9.99 Completion purchase is only offered to owners of that season's $2.99 Pass
  /// who have not yet completed all 11 levels.
  public static func canOfferCompletion(
    for seasonId: String,
    entitlements: [String: PassEntitlement]
  ) -> Bool {
    guard let season = PassCatalog.season(id: seasonId),
      let entitlement = entitlements[seasonId],
      entitlement.ownsPass,
      !entitlement.ownsCompletion
    else {
      return false
    }
    return reachedLevel(forPoints: entitlement.earnedPoints, in: season) < season.maxLevel
  }
}
