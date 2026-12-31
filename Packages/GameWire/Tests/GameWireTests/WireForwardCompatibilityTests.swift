import Foundation
import GameWire
import Testing

@Suite("Wire Forward Compatibility")
struct WireForwardCompatibilityTests {
  private static func encode<T: Encodable>(_ value: T) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    let data = try encoder.encode(value)
    return try #require(String(data: data, encoding: .utf8))
  }

  private static func decode<T: Decodable>(_ json: String, as type: T.Type) throws -> T {
    try JSONDecoder().decode(type, from: Data(json.utf8))
  }

  @Test("Unknown ClientMessage type decodes to .unknown without failing")
  func unknownClientMessageType() throws {
    let json =
      #"{"protocolVersion":1,"matchId":null,"seq":9,"type":"futureEmote","payload":{"emote":"monocleDrop","nested":[1,2,3]}}"#
    let envelope = try Self.decode(json, as: WireEnvelope<ClientMessage>.self)
    #expect(envelope.protocolVersion == 1)
    #expect(envelope.matchId == nil)
    #expect(envelope.seq == 9)
    #expect(envelope.message == .unknown(type: "futureEmote"))
  }

  @Test("Unknown ServerMessage type decodes to .unknown without failing")
  func unknownServerMessageType() throws {
    let json =
      #"{"protocolVersion":1,"matchId":null,"seq":42,"type":"seasonAnnouncement","payload":{"banner":"Winter Ball"}}"#
    let envelope = try Self.decode(json, as: WireEnvelope<ServerMessage>.self)
    #expect(envelope.protocolVersion == 1)
    #expect(envelope.matchId == nil)
    #expect(envelope.seq == 42)
    #expect(envelope.message == .unknown(type: "seasonAnnouncement"))
  }

  @Test("Unknown WirePhase kind decodes to .unknown without failing")
  func unknownWirePhaseKind() throws {
    let json = #"{"kind":"intermission","seconds":15}"#
    let phase = try Self.decode(json, as: WirePhase.self)
    #expect(phase == .unknown(kind: "intermission"))
  }

  @Test("Forward-compatible string enums decode unrecognized strings to .unknown")
  func unknownStringEnums() throws {
    #expect(
      try Self.decode(#""futureReason""#, as: QueueLeftReason.self) == .unknown("futureReason")
    )
    #expect(
      try Self.decode(#""futureReject""#, as: MoveRejectionReason.self) == .unknown("futureReject")
    )
    #expect(
      try Self.decode(#""futureError""#, as: WireErrorCode.self) == .unknown("futureError")
    )
    #expect(
      try Self.decode(#""futureOutcome""#, as: WireMatchOutcome.self) == .unknown("futureOutcome")
    )
    #expect(
      try Self.decode(#""futureEnd""#, as: WireEndReason.self) == .unknown("futureEnd")
    )
    #expect(
      try Self.decode(#""futureSide""#, as: WireForfeitSide.self) == .unknown("futureSide")
    )
    #expect(
      try Self.decode(#""futureWinner""#, as: WireRelativeWinner.self) == .unknown("futureWinner")
    )
  }

  @Test("Every known string enum value pins exact JSON string literals")
  func knownStringEnumsPinExactLiterals() throws {
    // QueueLeftReason
    #expect(try Self.encode(QueueLeftReason.requested) == #""requested""#)
    #expect(try Self.decode(#""requested""#, as: QueueLeftReason.self) == .requested)
    #expect(try Self.encode(QueueLeftReason.replaced) == #""replaced""#)
    #expect(try Self.decode(#""replaced""#, as: QueueLeftReason.self) == .replaced)
    #expect(try Self.encode(QueueLeftReason.serverDraining) == #""serverDraining""#)
    #expect(try Self.decode(#""serverDraining""#, as: QueueLeftReason.self) == .serverDraining)

    // MoveRejectionReason
    #expect(try Self.encode(MoveRejectionReason.staleTurn) == #""staleTurn""#)
    #expect(try Self.decode(#""staleTurn""#, as: MoveRejectionReason.self) == .staleTurn)
    #expect(try Self.encode(MoveRejectionReason.alreadySubmitted) == #""alreadySubmitted""#)
    #expect(
      try Self.decode(#""alreadySubmitted""#, as: MoveRejectionReason.self) == .alreadySubmitted
    )
    #expect(try Self.encode(MoveRejectionReason.outOfWindow) == #""outOfWindow""#)
    #expect(try Self.decode(#""outOfWindow""#, as: MoveRejectionReason.self) == .outOfWindow)
    #expect(try Self.encode(MoveRejectionReason.matchFinished) == #""matchFinished""#)
    #expect(try Self.decode(#""matchFinished""#, as: MoveRejectionReason.self) == .matchFinished)

    // WireErrorCode
    #expect(try Self.encode(WireErrorCode.unknownMessageType) == #""unknownMessageType""#)
    #expect(
      try Self.decode(#""unknownMessageType""#, as: WireErrorCode.self) == .unknownMessageType
    )
    #expect(try Self.encode(WireErrorCode.invalidPayload) == #""invalidPayload""#)
    #expect(try Self.decode(#""invalidPayload""#, as: WireErrorCode.self) == .invalidPayload)
    #expect(try Self.encode(WireErrorCode.incompleteBases) == #""incompleteBases""#)
    #expect(try Self.decode(#""incompleteBases""#, as: WireErrorCode.self) == .incompleteBases)
    #expect(try Self.encode(WireErrorCode.invalidLook) == #""invalidLook""#)
    #expect(try Self.decode(#""invalidLook""#, as: WireErrorCode.self) == .invalidLook)
    #expect(try Self.encode(WireErrorCode.invalidParty) == #""invalidParty""#)
    #expect(try Self.decode(#""invalidParty""#, as: WireErrorCode.self) == .invalidParty)
    #expect(try Self.encode(WireErrorCode.alreadyInMatch) == #""alreadyInMatch""#)
    #expect(try Self.decode(#""alreadyInMatch""#, as: WireErrorCode.self) == .alreadyInMatch)
    #expect(try Self.encode(WireErrorCode.notInMatch) == #""notInMatch""#)
    #expect(try Self.decode(#""notInMatch""#, as: WireErrorCode.self) == .notInMatch)
    #expect(try Self.encode(WireErrorCode.serverBusy) == #""serverBusy""#)
    #expect(try Self.decode(#""serverBusy""#, as: WireErrorCode.self) == .serverBusy)
    #expect(try Self.encode(WireErrorCode.unsupportedProtocol) == #""unsupportedProtocol""#)
    #expect(
      try Self.decode(#""unsupportedProtocol""#, as: WireErrorCode.self) == .unsupportedProtocol
    )
    #expect(try Self.encode(WireErrorCode.usernameRequired) == #""usernameRequired""#)
    #expect(
      try Self.decode(#""usernameRequired""#, as: WireErrorCode.self) == .usernameRequired
    )
    #expect(try Self.encode(WireErrorCode.consentRequired) == #""consentRequired""#)
    #expect(
      try Self.decode(#""consentRequired""#, as: WireErrorCode.self) == .consentRequired
    )

    // WireMatchOutcome
    #expect(try Self.encode(WireMatchOutcome.youWon) == #""youWon""#)
    #expect(try Self.decode(#""youWon""#, as: WireMatchOutcome.self) == .youWon)
    #expect(try Self.encode(WireMatchOutcome.opponentWon) == #""opponentWon""#)
    #expect(try Self.decode(#""opponentWon""#, as: WireMatchOutcome.self) == .opponentWon)
    #expect(try Self.encode(WireMatchOutcome.draw) == #""draw""#)
    #expect(try Self.decode(#""draw""#, as: WireMatchOutcome.self) == .draw)

    // WireEndReason
    #expect(try Self.encode(WireEndReason.completed) == #""completed""#)
    #expect(try Self.decode(#""completed""#, as: WireEndReason.self) == .completed)
    #expect(try Self.encode(WireEndReason.forfeitQuit) == #""forfeitQuit""#)
    #expect(try Self.decode(#""forfeitQuit""#, as: WireEndReason.self) == .forfeitQuit)
    #expect(try Self.encode(WireEndReason.forfeitMissedTurns) == #""forfeitMissedTurns""#)
    #expect(
      try Self.decode(#""forfeitMissedTurns""#, as: WireEndReason.self) == .forfeitMissedTurns
    )
    #expect(try Self.encode(WireEndReason.doubleForfeit) == #""doubleForfeit""#)
    #expect(try Self.decode(#""doubleForfeit""#, as: WireEndReason.self) == .doubleForfeit)

    // WireForfeitSide
    #expect(try Self.encode(WireForfeitSide.you) == #""you""#)
    #expect(try Self.decode(#""you""#, as: WireForfeitSide.self) == .you)
    #expect(try Self.encode(WireForfeitSide.opponent) == #""opponent""#)
    #expect(try Self.decode(#""opponent""#, as: WireForfeitSide.self) == .opponent)

    // WireRelativeWinner
    #expect(try Self.encode(WireRelativeWinner.you) == #""you""#)
    #expect(try Self.decode(#""you""#, as: WireRelativeWinner.self) == .you)
    #expect(try Self.encode(WireRelativeWinner.opponent) == #""opponent""#)
    #expect(try Self.decode(#""opponent""#, as: WireRelativeWinner.self) == .opponent)
    #expect(try Self.encode(WireRelativeWinner.none) == #""none""#)
    #expect(try Self.decode(#""none""#, as: WireRelativeWinner.self) == .none)
  }
}
