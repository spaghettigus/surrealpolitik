import Foundation
import GameCore

/// The text forms of GameCore values in the schema.
enum StoredValues {
  static func outcome(_ outcome: MatchOutcome) -> String {
    switch outcome {
    case .winner(.playerOne): "p1_win"
    case .winner(.playerTwo): "p2_win"
    case .draw: "draw"
    }
  }

  static func outcome(_ text: String) throws -> MatchOutcome {
    switch text {
    case "p1_win": .winner(.playerOne)
    case "p2_win": .winner(.playerTwo)
    case "draw": .draw
    default: throw MatchStoreError.invalidStoredData("outcome \(text)")
    }
  }

  static func endReason(_ reason: MatchEndReason) -> String {
    switch reason {
    case .completed: "completed"
    case .forfeitQuit: "forfeit_quit"
    case .forfeitMissedTurns: "forfeit_missed_turns"
    case .doubleForfeit: "double_forfeit"
    }
  }

  static func endReason(_ text: String) throws -> MatchEndReason {
    switch text {
    case "completed": .completed
    case "forfeit_quit": .forfeitQuit
    case "forfeit_missed_turns": .forfeitMissedTurns
    case "double_forfeit": .doubleForfeit
    default: throw MatchStoreError.invalidStoredData("end reason \(text)")
    }
  }

  /// `end_reason` decides between a scored ending and a voided one; `status` alone does not say.
  static func status(_ text: String, endReason: String?) throws -> PersistedMatchStatus {
    switch (text, endReason) {
    case ("in_progress", _): .inProgress
    case ("finished", voided): .voided
    case ("finished", _): .finished
    default: throw MatchStoreError.invalidStoredData("status \(text)")
    }
  }

  static let voided = "voided"

  static func seat(_ number: Int) throws -> PlayerSeat {
    switch number {
    case 1: .playerOne
    case 2: .playerTwo
    default: throw MatchStoreError.invalidStoredData("seat \(number)")
    }
  }

  static func number(_ seat: PlayerSeat) -> Int {
    seat == .playerOne ? 1 : 2
  }

  static func json(_ value: some Encodable) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    return String(decoding: try encoder.encode(value), as: UTF8.self)
  }

  static func decode<Value: Decodable>(_ type: Value.Type, from text: String) throws -> Value {
    do {
      return try JSONDecoder().decode(type, from: Data(text.utf8))
    } catch {
      throw MatchStoreError.invalidStoredData("\(type): \(error)")
    }
  }
}
