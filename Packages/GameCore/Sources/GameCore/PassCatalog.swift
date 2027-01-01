import Foundation

/// Outcome classification for deterministic, server-authoritative Content Pass EXP awards.
/// Losses count identically to wins; quits/abandons, unrated friend farming, and bots earn zero.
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

/// Reward track inside a 20-stage Dual-Track Election Pass season.
public enum PassTrackKind: String, CaseIterable, Codable, Hashable, Sendable {
  case free
  case paid
}

/// Server-driven seasonal availability window for an Election Pass.
/// - `active`: Current running season. Free-track rewards are claimable; Paid Pass is purchasable.
/// - `vaultClosed`: Past season closed to new free claims and standard Pass purchases; existing
///   Paid Pass owners still earn and claim forever.
/// - `specialReoffer`: Limited-time "Barrel Reserve" Vault Special re-opening a past Paid Pass
///   for purchase without shipping a client update.
public enum PassSeasonOfferState: String, CaseIterable, Codable, Hashable, Sendable {
  case active
  case vaultClosed = "vault_closed"
  case specialReoffer = "special_reoffer"

  public var allowsPassPurchase: Bool {
    self == .active || self == .specialReoffer
  }

  /// Forward-compatible decode: unknown future server offer states degrade fail-safe to
  /// `.vaultClosed` instead of failing the entire `PassStatusResponse` decode.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    let raw = try container.decode(String.self)
    self = PassSeasonOfferState(rawValue: raw) ?? .vaultClosed
  }
}

/// Authoritative definition of one semi-annual 20-Stage Dual-Track Election Pass season.
/// Once purchased ($2.99), a Pass NEVER expires; its optional $9.99 Completion is non-consumable.
public struct PassSeasonDefinition: Equatable, Hashable, Codable, Sendable, Identifiable {
  public let id: String
  public let title: String
  public let subtitle: String
  public let arcHeadline: String
  public let passProductId: String
  public let passPriceDisplay: String
  public let completionProductId: String
  public let completionPriceDisplay: String
  public let basePointsPerMatch: Int
  public let passPointsPerMatch: Int
  public let dailyFirstMatchBaseBonus: Int
  public let dailyFirstMatchPassBonus: Int
  public let doubleDownBaseBonus: Int
  public let doubleDownPassBonus: Int
  public let realpolitikBaseBonus: Int
  public let realpolitikPassBonus: Int
  /// Cumulative EXP required to reach stages `1...20` (20 entries; Stage 20 = 20,000 EXP).
  public let levelThresholds: [Int]
  /// Optional milestone chapter titles keyed by 1-indexed stage number (Stages 5, 10, 15, 20).
  public let milestoneTitles: [Int: String]

  public init(
    id: String,
    title: String,
    subtitle: String,
    arcHeadline: String = "The Great Molasses Election",
    passProductId: String,
    passPriceDisplay: String,
    completionProductId: String,
    completionPriceDisplay: String,
    basePointsPerMatch: Int,
    passPointsPerMatch: Int,
    dailyFirstMatchBaseBonus: Int = 50,
    dailyFirstMatchPassBonus: Int = 100,
    doubleDownBaseBonus: Int = 25,
    doubleDownPassBonus: Int = 50,
    realpolitikBaseBonus: Int = 50,
    realpolitikPassBonus: Int = 100,
    levelThresholds: [Int],
    milestoneTitles: [Int: String] = [:]
  ) {
    self.id = id
    self.title = title
    self.subtitle = subtitle
    self.arcHeadline = arcHeadline
    self.passProductId = passProductId
    self.passPriceDisplay = passPriceDisplay
    self.completionProductId = completionProductId
    self.completionPriceDisplay = completionPriceDisplay
    self.basePointsPerMatch = basePointsPerMatch
    self.passPointsPerMatch = passPointsPerMatch
    self.dailyFirstMatchBaseBonus = dailyFirstMatchBaseBonus
    self.dailyFirstMatchPassBonus = dailyFirstMatchPassBonus
    self.doubleDownBaseBonus = doubleDownBaseBonus
    self.doubleDownPassBonus = doubleDownPassBonus
    self.realpolitikBaseBonus = realpolitikBaseBonus
    self.realpolitikPassBonus = realpolitikPassBonus
    self.levelThresholds = levelThresholds
    self.milestoneTitles = milestoneTitles
  }

  public var maxLevel: Int { levelThresholds.count }
  public var capstonePoints: Int { levelThresholds.last ?? 0 }

  /// Cumulative EXP required for a 1-indexed stage (`1...maxLevel`).
  public func pointsRequired(forLevel level: Int) -> Int? {
    guard level >= 1, level <= levelThresholds.count else { return nil }
    return levelThresholds[level - 1]
  }

  /// Optional narrative chapter headline for milestone stages (5, 10, 15, 20).
  public func milestoneTitle(forLevel level: Int) -> String? {
    milestoneTitles[level]
  }
}

/// Per-season player entitlement, earned EXP, explicit claimed stage ledgers, and offer window.
/// Backward-compatible decoder handles older payloads missing claimed/offer/daily fields cleanly.
public struct PassEntitlement: Equatable, Hashable, Codable, Sendable {
  public var seasonId: String
  /// Purchased the $2.99 non-expiring Election Pass (Instant Package + 2x EXP + never expires).
  public var ownsPass: Bool
  /// Purchased the optional $9.99 non-consumable Pass Completion (unlocks all 20 stages immediately).
  public var ownsCompletion: Bool
  /// Cumulative integer Pass EXP earned in this season (matches played before buying still count).
  public var earnedPoints: Int
  /// Explicit Free-track stage numbers (`1...maxLevel`) permanently claimed by this player.
  public var claimedFreeLevels: Set<Int>
  /// Explicit Paid-track stage numbers (`1...maxLevel`) permanently claimed by this player.
  public var claimedPaidLevels: Set<Int>
  /// Server-driven offer state (`active`, `vaultClosed`, `specialReoffer`).
  public var offerState: PassSeasonOfferState
  /// Optional UTC deadline for a limited-time Vault Special re-offer.
  public var specialOfferEndsAt: Date?
  /// `true` once today's Morning Edition first-debate bonus EXP has already been awarded (UTC day).
  public var dailyBonusClaimedToday: Bool

  public init(
    seasonId: String,
    ownsPass: Bool = false,
    ownsCompletion: Bool = false,
    earnedPoints: Int = 0,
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
    self.claimedFreeLevels = claimedFreeLevels
    self.claimedPaidLevels = claimedPaidLevels
    self.offerState = offerState
    self.specialOfferEndsAt = specialOfferEndsAt
    self.dailyBonusClaimedToday = dailyBonusClaimedToday
  }

  private enum CodingKeys: String, CodingKey {
    case seasonId
    case ownsPass
    case ownsCompletion
    case earnedPoints
    case claimedFreeLevels
    case claimedPaidLevels
    case offerState
    case specialOfferEndsAt
    case dailyBonusClaimedToday
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self.seasonId = try container.decode(String.self, forKey: .seasonId)
    self.ownsPass = try container.decodeIfPresent(Bool.self, forKey: .ownsPass) ?? false
    self.ownsCompletion =
      try container.decodeIfPresent(Bool.self, forKey: .ownsCompletion) ?? false
    self.earnedPoints = max(
      0, try container.decodeIfPresent(Int.self, forKey: .earnedPoints) ?? 0)
    self.claimedFreeLevels = Set(
      try container.decodeIfPresent([Int].self, forKey: .claimedFreeLevels) ?? [])
    self.claimedPaidLevels = Set(
      try container.decodeIfPresent([Int].self, forKey: .claimedPaidLevels) ?? [])
    self.offerState =
      try container.decodeIfPresent(PassSeasonOfferState.self, forKey: .offerState) ?? .active
    self.specialOfferEndsAt = try container.decodeIfPresent(
      Date.self, forKey: .specialOfferEndsAt)
    self.dailyBonusClaimedToday =
      try container.decodeIfPresent(Bool.self, forKey: .dailyBonusClaimedToday) ?? false
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(seasonId, forKey: .seasonId)
    try container.encode(ownsPass, forKey: .ownsPass)
    try container.encode(ownsCompletion, forKey: .ownsCompletion)
    try container.encode(earnedPoints, forKey: .earnedPoints)
    if !claimedFreeLevels.isEmpty {
      try container.encode(claimedFreeLevels.sorted(), forKey: .claimedFreeLevels)
    }
    if !claimedPaidLevels.isEmpty {
      try container.encode(claimedPaidLevels.sorted(), forKey: .claimedPaidLevels)
    }
    if offerState != .active {
      try container.encode(offerState, forKey: .offerState)
    }
    try container.encodeIfPresent(specialOfferEndsAt, forKey: .specialOfferEndsAt)
    if dailyBonusClaimedToday {
      try container.encode(dailyBonusClaimedToday, forKey: .dailyBonusClaimedToday)
    }
  }
}

/// Authoritative catalog of semi-annual 20-stage Dual-Track Election Passes.
public enum PassCatalog {
  public static let season1Id = "2027-s1"
  /// The currently running semi-annual Election Pass season for new matches.
  public static let activeSeasonId = season1Id

  /// Season 1 ("The Great Molasses Election" / Midnight Grand Opera):
  /// 20 dual-track stages (1+ Free + 1+ Paid reward at every single stage, 20,000 EXP Capstone).
  /// Fast early unlocks (Stage 1 at 200 EXP), ~15-20 hours of play with Paid 2x + Morning Edition
  /// daily bonuses, ~30-40 hours on the Free track.
  public static let season1 = PassSeasonDefinition(
    id: season1Id,
    title: "Midnight Grand Opera",
    subtitle: "Season 1 · The Great Molasses Election",
    arcHeadline: "The Great Molasses Election",
    passProductId: "com.surrealdente.surrealpolitik.pass.2027s1",
    passPriceDisplay: "$2.99",
    completionProductId: "com.surrealdente.surrealpolitik.pass.2027s1.complete",
    completionPriceDisplay: "$9.99",
    basePointsPerMatch: 50,
    passPointsPerMatch: 100,
    dailyFirstMatchBaseBonus: 50,
    dailyFirstMatchPassBonus: 100,
    doubleDownBaseBonus: 25,
    doubleDownPassBonus: 50,
    realpolitikBaseBonus: 50,
    realpolitikPassBonus: 100,
    levelThresholds: [
      200,  // Stage 1
      450,  // Stage 2
      750,  // Stage 3
      1100,  // Stage 4
      1500,  // Stage 5  (Milestone: Sticky Headlines)
      2400,  // Stage 6
      3300,  // Stage 7
      4300,  // Stage 8
      5300,  // Stage 9
      6400,  // Stage 10 (Milestone: The Emerald Alibi)
      7500,  // Stage 11
      8700,  // Stage 12
      9900,  // Stage 13
      11200,  // Stage 14
      12600,  // Stage 15 (Milestone: Intermission at the Flood Line)
      14000,  // Stage 16
      15500,  // Stage 17
      17000,  // Stage 18
      18500,  // Stage 19
      20000,  // Stage 20 (Capstone: The Midnight Aria of Ballyhoo)
    ],
    milestoneTitles: [
      5: "Sticky Headlines",
      10: "The Emerald Alibi",
      15: "Intermission at the Flood Line",
      20: "The Midnight Aria of Ballyhoo",
    ]
  )

  public static let allSeasons: [PassSeasonDefinition] = [season1]

  public static func season(id: String) -> PassSeasonDefinition? {
    allSeasons.first { $0.id == id }
  }
}

/// Pure-integer Dual-Track Pass progress, explicit claim eligibility, and derived ownership rules.
/// Strictly isolated from competitive Rating math (zero pay-to-win).
public enum PassProgressEngine {
  /// EXP awarded for one match, including optional Morning Edition daily bonus and Best-of-3
  /// Double Down / REALPOLITIK series escalation bonus.
  /// Losses earn identically to wins; quits and bot matches always earn 0.
  public static func pointsAwarded(
    for outcome: MatchPassOutcome,
    ownsPass: Bool,
    isDailyFirstMatch: Bool = false,
    seriesGame: Int = 1,
    season: PassSeasonDefinition = PassCatalog.season1
  ) -> Int {
    switch outcome {
    case .completedHumanMatch, .opponentForfeitedAfterOpening:
      var total = ownsPass ? season.passPointsPerMatch : season.basePointsPerMatch
      if isDailyFirstMatch {
        total += ownsPass ? season.dailyFirstMatchPassBonus : season.dailyFirstMatchBaseBonus
      }
      if seriesGame == 2 {
        total += ownsPass ? season.doubleDownPassBonus : season.doubleDownBaseBonus
      } else if seriesGame >= 3 {
        total += ownsPass ? season.realpolitikPassBonus : season.realpolitikBaseBonus
      }
      return total
    case .selfForfeitedOrAbandoned, .botPractice:
      return 0
    }
  }

  /// Highest reached stage (`0...season.maxLevel`) from cumulative EXP alone.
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

  /// Effective reached stage for Free & Paid eligibility (Completion unlocks all 20 stages).
  public static func effectiveLevel(
    for entitlement: PassEntitlement,
    in season: PassSeasonDefinition = PassCatalog.season1
  ) -> Int {
    if entitlement.ownsCompletion && entitlement.ownsPass {
      return season.maxLevel
    }
    return reachedLevel(forPoints: entitlement.earnedPoints, in: season)
  }

  /// Whether a specific `(track, level)` stage is currently eligible to be claimed by this player.
  /// - Free track: claimable strictly while the season is `.active`, OR anytime if the player owns
  ///   this season's Paid Pass (expired free claims reopen if the Pass is bought on a Vault Special!).
  /// - Paid track: requires `ownsPass == true`; never expires once owned.
  public static func canClaim(
    track: PassTrackKind,
    level: Int,
    entitlement: PassEntitlement,
    in season: PassSeasonDefinition = PassCatalog.season1
  ) -> Bool {
    guard level >= 1, level <= season.maxLevel else { return false }
    // Pass Completion already unlocks all Free + Paid stages directly without creating unearned
    // ledger rows, so revoking Completion cleanly returns the player to their earned EXP progress.
    guard !(entitlement.ownsCompletion && entitlement.ownsPass) else { return false }
    let reached = effectiveLevel(for: entitlement, in: season)
    guard reached >= level else { return false }
    switch track {
    case .free:
      guard !entitlement.claimedFreeLevels.contains(level) else { return false }
      return entitlement.offerState == .active || entitlement.ownsPass
    case .paid:
      guard entitlement.ownsPass, !entitlement.claimedPaidLevels.contains(level) else {
        return false
      }
      return true
    }
  }

  /// All `(track, level)` pairs currently claimable in `season`.
  public static func claimableRewards(
    for entitlement: PassEntitlement,
    in season: PassSeasonDefinition = PassCatalog.season1
  ) -> [(track: PassTrackKind, level: Int)] {
    var pairs: [(PassTrackKind, Int)] = []
    for level in 1...season.maxLevel {
      if canClaim(track: .free, level: level, entitlement: entitlement, in: season) {
        pairs.append((.free, level))
      }
      if canClaim(track: .paid, level: level, entitlement: entitlement, in: season) {
        pairs.append((.paid, level))
      }
    }
    return pairs
  }

  /// Total claimable Free + Paid stage buttons ready across all seasons in `entitlements`.
  public static func totalClaimableCount(entitlements: [String: PassEntitlement]) -> Int {
    var total = 0
    for season in PassCatalog.allSeasons {
      let ent = entitlements[season.id] ?? PassEntitlement(seasonId: season.id)
      total += claimableRewards(for: ent, in: season).count
    }
    return total
  }

  /// Whether a Free-track stage was earned but expired unclaimed after the season closed.
  public static func isExpiredFreeStage(
    level: Int,
    entitlement: PassEntitlement,
    in season: PassSeasonDefinition = PassCatalog.season1
  ) -> Bool {
    guard level >= 1, level <= season.maxLevel else { return false }
    guard !entitlement.ownsPass, entitlement.offerState != .active else { return false }
    guard !entitlement.claimedFreeLevels.contains(level) else { return false }
    return reachedLevel(forPoints: entitlement.earnedPoints, in: season) >= level
  }

  /// Single derived ownership check used by Wardrobe UI and server queue validation.
  /// - `.baseFree`: always owned.
  /// - `.passInstant`: owned immediately upon owning the season's Paid Pass.
  /// - `.passFreeLevel`: permanently owned once explicitly claimed (even after season closes!),
  ///   or unlocked immediately on Pass Completion.
  /// - `.passPaidLevel` / legacy `.passLevel`: owned once Paid Pass is owned AND either
  ///   Completion is owned or that Paid stage is explicitly claimed.
  public static func isOwned(
    unlock: CosmeticUnlock,
    entitlements: [String: PassEntitlement]
  ) -> Bool {
    if unlock.isFreeBase {
      return true
    }
    guard let seasonId = unlock.seasonId,
      let entitlement = entitlements[seasonId]
    else {
      return false
    }
    switch unlock.kind {
    case CosmeticUnlock.Kind.passInstant:
      return entitlement.ownsPass
    case CosmeticUnlock.Kind.passFreeLevel:
      guard let requiredLevel = unlock.level,
        let season = PassCatalog.season(id: seasonId),
        requiredLevel >= 1, requiredLevel <= season.maxLevel
      else {
        return false
      }
      if entitlement.claimedFreeLevels.contains(requiredLevel) {
        return true
      }
      return entitlement.ownsPass && entitlement.ownsCompletion
    case CosmeticUnlock.Kind.passPaidLevel, CosmeticUnlock.Kind.passLevel:
      guard entitlement.ownsPass,
        let requiredLevel = unlock.level,
        let season = PassCatalog.season(id: seasonId),
        requiredLevel >= 1, requiredLevel <= season.maxLevel
      else {
        return false
      }
      if entitlement.ownsCompletion {
        return true
      }
      return entitlement.claimedPaidLevels.contains(requiredLevel)
    default:
      return false
    }
  }

  /// The $9.99 Completion purchase is only offered to owners of that season's $2.99 Pass
  /// who have not yet completed all 20 stages.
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
