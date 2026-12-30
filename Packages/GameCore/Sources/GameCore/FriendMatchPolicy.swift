/// How much a friend match still counts toward Elo and Party Votes this week.
public enum FriendMatchEfficiencyTier: String, Codable, Hashable, Sendable {
  case full
  case reduced
  case friendlyOnly
}

/// Tunable limits for friend invite matches. All ratios are basis points (`1000 == 1.00×`).
public struct FriendMatchConfig: Codable, Hashable, Sendable {
  public var weeklyFullMatchesGlobal: Int
  public var weeklyFullMatchesPerPair: Int?
  public var reducedEfficiencyBps: Int
  public var weeklyHardCapPerPair: Int?
  public var weeklyHardCapGlobal: Int?
  public var countsTowardPublicStandingsGate: Bool
  public var inviteExpirationSeconds: Int

  public init(
    weeklyFullMatchesGlobal: Int = 10,
    weeklyFullMatchesPerPair: Int? = 3,
    reducedEfficiencyBps: Int = 330,
    weeklyHardCapPerPair: Int? = 10,
    weeklyHardCapGlobal: Int? = 25,
    countsTowardPublicStandingsGate: Bool = false,
    inviteExpirationSeconds: Int = 600
  ) {
    self.weeklyFullMatchesGlobal = weeklyFullMatchesGlobal
    self.weeklyFullMatchesPerPair = weeklyFullMatchesPerPair
    self.reducedEfficiencyBps = reducedEfficiencyBps
    self.weeklyHardCapPerPair = weeklyHardCapPerPair
    self.weeklyHardCapGlobal = weeklyHardCapGlobal
    self.countsTowardPublicStandingsGate = countsTowardPublicStandingsGate
    self.inviteExpirationSeconds = inviteExpirationSeconds
  }

  public static let proposedV1 = FriendMatchConfig()
}

public struct FriendMatchEfficiencyResult: Codable, Hashable, Sendable {
  public let efficiencyBps: Int
  public let tier: FriendMatchEfficiencyTier
  /// Full-efficiency matches left this week once this one is counted.
  public let remainingFullGlobalAfter: Int
  /// Same, against this opponent. `nil` when there is no per-pair budget.
  public let remainingFullPairAfter: Int?

  public init(
    efficiencyBps: Int,
    tier: FriendMatchEfficiencyTier,
    remainingFullGlobalAfter: Int,
    remainingFullPairAfter: Int?
  ) {
    self.efficiencyBps = efficiencyBps
    self.tier = tier
    self.remainingFullGlobalAfter = remainingFullGlobalAfter
    self.remainingFullPairAfter = remainingFullPairAfter
  }
}

public enum FriendMatchPolicy {
  /// Rates the next friend match from the counts of those already played this week.
  public static func evaluate(
    priorGlobalMatchesThisWeek: Int,
    priorPairMatchesThisWeek: Int,
    config: FriendMatchConfig = .proposedV1
  ) -> FriendMatchEfficiencyResult {
    let priorGlobal = max(0, priorGlobalMatchesThisWeek)
    let priorPair = max(0, priorPairMatchesThisWeek)
    let fullGlobal = max(0, config.weeklyFullMatchesGlobal)
    let fullPair = config.weeklyFullMatchesPerPair.map { max(0, $0) }
    let hardCapGlobal = config.weeklyHardCapGlobal.map { max(0, $0) }
    let hardCapPair = config.weeklyHardCapPerPair.map { max(0, $0) }
    let reducedBps = max(0, config.reducedEfficiencyBps)

    let hitHardCap =
      (hardCapGlobal.map { priorGlobal >= $0 } ?? false)
      || (hardCapPair.map { priorPair >= $0 } ?? false)
    let withinFullBudget =
      priorGlobal < fullGlobal && (fullPair.map { priorPair < $0 } ?? true)

    let efficiencyBps: Int
    let tier: FriendMatchEfficiencyTier
    if hitHardCap {
      efficiencyBps = 0
      tier = .friendlyOnly
    } else if withinFullBudget {
      efficiencyBps = 1_000
      tier = .full
    } else if reducedBps == 0 {
      efficiencyBps = 0
      tier = .friendlyOnly
    } else {
      efficiencyBps = reducedBps
      tier = .reduced
    }

    let remainingGlobal = priorGlobal < fullGlobal ? (fullGlobal - 1 - priorGlobal) : 0
    let remainingPair = fullPair.map { cap in priorPair < cap ? (cap - 1 - priorPair) : 0 }

    return FriendMatchEfficiencyResult(
      efficiencyBps: efficiencyBps,
      tier: tier,
      remainingFullGlobalAfter: remainingGlobal,
      remainingFullPairAfter: remainingPair
    )
  }

  /// Scales a rating or vote delta. A reduced but non-zero efficiency never rounds a delta to zero.
  public static func applyEfficiency(delta: Int, efficiencyBps: Int) -> Int {
    guard delta != 0, efficiencyBps > 0 else { return 0 }
    let isNegative = delta < 0
    let absDelta: UInt = delta == Int.min ? UInt(Int.max) + 1 : UInt(abs(delta))
    let product = absDelta.multipliedFullWidth(by: UInt(efficiencyBps))
    let scaledMag: UInt
    if product.high >= 1_000 {
      scaledMag = UInt(Int.max)
    } else {
      let (q, _) = UInt(1_000).dividingFullWidth(product)
      scaledMag = q
    }
    if efficiencyBps < 1_000 && scaledMag == 0 {
      return isNegative ? -1 : 1
    }
    if isNegative {
      return scaledMag >= UInt(Int.max) ? -Int.max : -Int(scaledMag)
    }
    return scaledMag >= UInt(Int.max) ? Int.max : Int(scaledMag)
  }
}

/// A six-character challenge code that avoids lookalike characters (`0/O`, `1/I/L`).
public struct FriendInviteCode: Codable, Hashable, Sendable {
  public static let alphabet: [Character] = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789")
  public static let codeLength: Int = 6

  public let value: String

  /// Accepts what a player types or pastes: any case, with spaces or hyphens.
  public init?(normalizing raw: String) {
    var normalized = ""
    for scalar in raw.unicodeScalars {
      if scalar == "-" || scalar.properties.isWhitespace { continue }
      guard normalized.count < Self.codeLength else { return nil }
      // ASCII only, so no locale or Unicode case mapping can turn another letter into a valid one.
      guard scalar.isASCII else { return nil }
      var byte = UInt8(scalar.value)
      if (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte) {
        byte -= UInt8(ascii: "a") - UInt8(ascii: "A")
      }
      let character = Character(Unicode.Scalar(byte))
      guard Self.alphabet.contains(character) else { return nil }
      normalized.append(character)
    }
    guard normalized.count == Self.codeLength else { return nil }
    self.value = normalized
  }

  private init(validated value: String) {
    self.value = value
  }

  private enum CodingKeys: String, CodingKey {
    case value
  }

  /// Decoding applies the same validation, so a payload cannot create a code the app would refuse.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let raw = try container.decode(String.self, forKey: .value)
    guard let code = FriendInviteCode(normalizing: raw) else {
      throw DecodingError.dataCorruptedError(
        forKey: .value, in: container, debugDescription: "Not a friend invite code.")
    }
    self = code
  }

  public static func generate<R: RandomNumberGenerator>(using rng: inout R) -> FriendInviteCode {
    var value = ""
    for _ in 0..<codeLength {
      value.append(alphabet[Int.random(in: alphabet.indices, using: &rng)])
    }
    return FriendInviteCode(validated: value)
  }
}
