import Foundation

public enum UsernameValidationError: Error, Equatable, Sendable {
  case invalidShape
  case tooManyConsecutiveDigits
  case reserved
  case profane
}

/// Validates player stage names against shape, personal-data, reserved, and profanity rules.
public enum UsernamePolicy {
  public static let minLength = 3
  public static let maxLength = 16
  public static let maxConsecutiveDigits = 6
  public static let changeCooldownDays = 30

  private static let reservedFolded: Set<String> = [
    "staff", "system", "admin", "moderator", "support", "official",
    "surrealpolitik", "surrealdente", "guest", "deleted", "formercandidate",
    "opponent", "computer", "radical", "liberal", "moderate", "conservative", "reactionary",
  ]

  /// Compact server-side profanity denylist matched against folded usernames.
  private static let exactProfanityFolded: Set<String> = [
    "ass", "cum", "fag", "prick", "spic", "tit", "wtf",
  ]

  private static let substringProfanityFolded: [String] = [
    "arsehole", "asshole", "bastard", "bitch", "blowjob", "bollocks", "bullshit",
    "chink", "cocksuck", "cunt", "dickhead", "dipshit", "dumbass", "faggot",
    "fuck", "goddamn", "handjob", "jackass", "jerkoff", "kike", "motherfuck",
    "nigger", "nigga", "penis", "piss", "pussy", "retard",
    "shit", "slut", "twat", "vagina", "wanker", "whore",
  ]

  public static func validate(_ username: String) throws(UsernameValidationError) {
    let scalars = Array(username.unicodeScalars)
    guard (minLength...maxLength).contains(scalars.count) else {
      throw .invalidShape
    }
    guard isASCIILetter(scalars[0]) else {
      throw .invalidShape
    }

    var consecutiveDigits = 0
    var underscoreStrippedDigits = 0
    for scalar in scalars {
      guard isASCIILetter(scalar) || isASCIIDigit(scalar) || scalar == "_" else {
        throw .invalidShape
      }
      if isASCIIDigit(scalar) {
        consecutiveDigits += 1
        underscoreStrippedDigits += 1
        if consecutiveDigits > maxConsecutiveDigits
          || underscoreStrippedDigits > maxConsecutiveDigits
        {
          throw .tooManyConsecutiveDigits
        }
      } else if scalar == "_" {
        consecutiveDigits = 0
      } else {
        consecutiveDigits = 0
        underscoreStrippedDigits = 0
      }
    }

    let folded = fold(username)
    if reservedFolded.contains(folded) {
      throw .reserved
    }
    if exactProfanityFolded.contains(folded)
      || substringProfanityFolded.contains(where: { folded.contains($0) })
    {
      throw .profane
    }
  }

  /// Lowercases, strips underscores, and folds leetspeak digits (`0->o 1->i 3->e 4->a 5->s 7->t`).
  public static func fold(_ username: String) -> String {
    var result = String()
    result.reserveCapacity(username.count)
    for scalar in username.lowercased().unicodeScalars {
      switch scalar {
      case "_": continue
      case "0": result.append("o")
      case "1": result.append("i")
      case "3": result.append("e")
      case "4": result.append("a")
      case "5": result.append("s")
      case "7": result.append("t")
      default: result.unicodeScalars.append(scalar)
      }
    }
    return result
  }

  private static func isASCIILetter(_ scalar: UnicodeScalar) -> Bool {
    (scalar >= "A" && scalar <= "Z") || (scalar >= "a" && scalar <= "z")
  }

  private static func isASCIIDigit(_ scalar: UnicodeScalar) -> Bool {
    scalar >= "0" && scalar <= "9"
  }
}
