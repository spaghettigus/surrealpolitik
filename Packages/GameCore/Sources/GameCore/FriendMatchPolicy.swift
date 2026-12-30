/// How much a friend match still counts toward Elo and Party Votes this week.
public enum FriendMatchEfficiencyTier: String, Codable, Hashable, Sendable, CaseIterable {
  case full
  case reduced
  case salonExhibition
}

/// Tunable limits for friend invite matches. All ratios are basis points (`10_000 == 1.00×`).
public struct FriendMatchConfig: Codable, Hashable, Sendable {
  public var weeklyFullMatchesGlobal: Int
  public var weeklyHardCapGlobal: Int
  public var weeklyFullMatchesPerPair: Int
  public var weeklyHardCapPerPair: Int
  public var reducedEfficiencyBps: Int
  public var favoriteLeadTaperStartElo: Int
  public var favoriteLeadTaperZeroElo: Int
  public var maxFriendMatchesTowardFiveGameStandings: Int
  public var minPublicMatchesForFiveGameStandings: Int
  public var inviteExpirationSeconds: Int

  public init(
    weeklyFullMatchesGlobal: Int = 10,
    weeklyHardCapGlobal: Int = 22,
    weeklyFullMatchesPerPair: Int = 3,
    weeklyHardCapPerPair: Int = 6,
    reducedEfficiencyBps: Int = 3_333,
    favoriteLeadTaperStartElo: Int = 250,
    favoriteLeadTaperZeroElo: Int = 350,
    maxFriendMatchesTowardFiveGameStandings: Int = 2,
    minPublicMatchesForFiveGameStandings: Int = 3,
    inviteExpirationSeconds: Int = 900
  ) {
    self.weeklyFullMatchesGlobal = weeklyFullMatchesGlobal
    self.weeklyHardCapGlobal = weeklyHardCapGlobal
    self.weeklyFullMatchesPerPair = weeklyFullMatchesPerPair
    self.weeklyHardCapPerPair = weeklyHardCapPerPair
    self.reducedEfficiencyBps = reducedEfficiencyBps
    self.favoriteLeadTaperStartElo = favoriteLeadTaperStartElo
    self.favoriteLeadTaperZeroElo = favoriteLeadTaperZeroElo
    self.maxFriendMatchesTowardFiveGameStandings = maxFriendMatchesTowardFiveGameStandings
    self.minPublicMatchesForFiveGameStandings = minPublicMatchesForFiveGameStandings
    self.inviteExpirationSeconds = inviteExpirationSeconds
  }

  public static let v1 = FriendMatchConfig()
}

public struct FriendMatchEfficiencyResult: Codable, Hashable, Sendable {
  public let efficiencyBps: Int
  public let tier: FriendMatchEfficiencyTier
  /// Full-efficiency matches left this week for the binding player once this one is counted.
  public let remainingFullGlobalAfter: Int
  /// Full-efficiency matches left this week against this opponent once this one is counted.
  public let remainingFullPairAfter: Int

  public init(
    efficiencyBps: Int,
    tier: FriendMatchEfficiencyTier,
    remainingFullGlobalAfter: Int,
    remainingFullPairAfter: Int
  ) {
    self.efficiencyBps = efficiencyBps
    self.tier = tier
    self.remainingFullGlobalAfter = remainingFullGlobalAfter
    self.remainingFullPairAfter = remainingFullPairAfter
  }
}

public enum FriendMatchPolicy {
  /// Evaluates the next friend match using symmetric weekly caps (`max(gA, gB)`) and an optional
  /// asymmetric favorite-lead Elo taper (`+250..+350` -> `0 bps`).
  public static func evaluate(
    priorGlobalMatchesPlayerA: Int,
    priorGlobalMatchesPlayerB: Int,
    priorPairMatchesThisWeek: Int,
    winnerPriorElo: Int? = nil,
    loserPriorElo: Int? = nil,
    config: FriendMatchConfig = .v1
  ) -> FriendMatchEfficiencyResult {
    let effectiveGlobal = max(max(0, priorGlobalMatchesPlayerA), max(0, priorGlobalMatchesPlayerB))
    let priorPair = max(0, priorPairMatchesThisWeek)

    let fullGlobal = max(0, config.weeklyFullMatchesGlobal)
    let hardCapGlobal = max(0, config.weeklyHardCapGlobal)
    let fullPair = max(0, config.weeklyFullMatchesPerPair)
    let hardCapPair = max(0, config.weeklyHardCapPerPair)
    let reducedBps = min(10_000, max(0, config.reducedEfficiencyBps))

    let baseBps: Int
    if priorPair >= hardCapPair || effectiveGlobal >= hardCapGlobal {
      baseBps = 0
    } else if priorPair < fullPair && effectiveGlobal < fullGlobal {
      baseBps = 10_000
    } else {
      baseBps = reducedBps
    }

    let finalBps: Int
    if baseBps > 0, let winnerElo = winnerPriorElo, let loserElo = loserPriorElo {
      let (difference, leadOverflow) = winnerElo.subtractingReportingOverflow(loserElo)
      let lead = leadOverflow ? (winnerElo >= 0 ? Int.max : Int.min) : difference
      let taperStart = config.favoriteLeadTaperStartElo
      let taperZero = config.favoriteLeadTaperZeroElo
      if lead <= taperStart {
        finalBps = baseBps
      } else if lead >= taperZero || taperZero <= taperStart {
        finalBps = 0
      } else {
        // Both differences are positive here, so the wrapped bit pattern is the exact unsigned value
        // even when the signed subtraction overflows.
        let span = UInt64(truncatingIfNeeded: taperZero.subtractingReportingOverflow(taperStart).0)
        let remaining = UInt64(truncatingIfNeeded: taperZero.subtractingReportingOverflow(lead).0)
        let product = UInt64(baseBps).multipliedFullWidth(by: remaining)
        if product.high >= span {
          finalBps = baseBps
        } else {
          let (quotient, _) = span.dividingFullWidth(product)
          finalBps = min(baseBps, Int(quotient))
        }
      }
    } else {
      finalBps = baseBps
    }

    let tier: FriendMatchEfficiencyTier
    if finalBps <= 0 {
      tier = .salonExhibition
    } else if finalBps >= 10_000 {
      tier = .full
    } else {
      tier = .reduced
    }

    // An exhibition counts for nothing, so it does not use up a full-stakes slot.
    let used = tier == .salonExhibition ? 0 : 1
    let remainingGlobal = effectiveGlobal < fullGlobal ? (fullGlobal - used - effectiveGlobal) : 0
    let remainingPair = priorPair < fullPair ? (fullPair - used - priorPair) : 0

    return FriendMatchEfficiencyResult(
      efficiencyBps: finalBps,
      tier: tier,
      remainingFullGlobalAfter: remainingGlobal,
      remainingFullPairAfter: remainingPair
    )
  }

  /// Whether a player has played enough to appear in five-game standings: at least
  /// `minPublicMatchesForFiveGameStandings` public matches, with rated friend matches filling at most
  /// `maxFriendMatchesTowardFiveGameStandings` of the five.
  public static func isQualifiedForFiveGameStandings(
    publicHumanMatches: Int,
    ratedFriendMatches: Int,
    config: FriendMatchConfig = .v1
  ) -> Bool {
    let friends = min(
      max(0, ratedFriendMatches), max(0, config.maxFriendMatchesTowardFiveGameStandings))
    return publicHumanMatches >= config.minPublicMatchesForFiveGameStandings
      && PartyElectionCalculator.clampedAdd(publicHumanMatches, friends) >= 5
  }

  /// Scales a rating or vote delta against `10_000` bps. A reduced but non-zero efficiency never
  /// rounds a non-zero delta to zero.
  /// `efficiencyBps` is clamped to `0...10_000`, so it never amplifies a delta.
  public static func applyEfficiency(delta: Int, efficiencyBps: Int) -> Int {
    guard delta != 0, efficiencyBps > 0 else { return 0 }
    let bps = min(10_000, efficiencyBps)
    let isNegative = delta < 0
    let absDelta: UInt64 = delta == Int.min ? UInt64(Int.max) + 1 : UInt64(abs(delta))
    let product = absDelta.multipliedFullWidth(by: UInt64(bps))
    let denom: UInt64 = 10_000
    let scaledMag: UInt64
    if product.high >= denom {
      scaledMag = UInt64(Int.max)
    } else {
      let (q, _) = denom.dividingFullWidth(product)
      scaledMag = q
    }
    if bps < 10_000 && scaledMag == 0 {
      return isNegative ? -1 : 1
    }
    if isNegative {
      return scaledMag >= UInt64(Int.max) ? -Int.max : -Int(scaledMag)
    }
    return scaledMag >= UInt64(Int.max) ? Int.max : Int(scaledMag)
  }
}

/// A six-character challenge code using a 27-character vowel-free unambiguous alphabet
/// (omits `0/O`, `1/I/L`, and vowels `A/E/I/O/U/Y`).
public struct FriendInviteCode: Codable, Hashable, Sendable {
  public static let alphabet: [Character] = Array("23456789BCDFGHJKMNPQRSTVWXZ")
  public static let codeLength: Int = 6

  public let value: String

  /// Accepts what a player types or pastes: any ASCII case, with spaces or hyphens.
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
        forKey: .value, in: container, debugDescription: "Not a valid friend invite code.")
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
