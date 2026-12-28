import Foundation
import GameWire
import Testing

@Suite("Wire Forward Compatibility")
struct WireForwardCompatibilityTests {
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
  }

  @Test("Known string enum values round-trip cleanly")
  func knownStringEnumsRoundTrip() throws {
    let queueLeft: [QueueLeftReason] = [.requested, .replaced, .serverDraining]
    for value in queueLeft {
      let data = try JSONEncoder().encode(value)
      #expect(try JSONDecoder().decode(QueueLeftReason.self, from: data) == value)
    }

    let rejections: [MoveRejectionReason] = [
      .staleTurn, .alreadySubmitted, .outOfWindow, .matchFinished,
    ]
    for value in rejections {
      let data = try JSONEncoder().encode(value)
      #expect(try JSONDecoder().decode(MoveRejectionReason.self, from: data) == value)
    }

    let errors: [WireErrorCode] = [
      .unknownMessageType, .invalidPayload, .incompleteBases, .invalidLook,
      .alreadyInMatch, .notInMatch, .serverBusy, .unsupportedProtocol,
    ]
    for value in errors {
      let data = try JSONEncoder().encode(value)
      #expect(try JSONDecoder().decode(WireErrorCode.self, from: data) == value)
    }

    let outcomes: [WireMatchOutcome] = [.youWon, .opponentWon, .draw]
    for value in outcomes {
      let data = try JSONEncoder().encode(value)
      #expect(try JSONDecoder().decode(WireMatchOutcome.self, from: data) == value)
    }

    let reasons: [WireEndReason] = [
      .completed, .forfeitQuit, .forfeitMissedTurns, .doubleForfeit,
    ]
    for value in reasons {
      let data = try JSONEncoder().encode(value)
      #expect(try JSONDecoder().decode(WireEndReason.self, from: data) == value)
    }

    let sides: [WireForfeitSide] = [.you, .opponent]
    for value in sides {
      let data = try JSONEncoder().encode(value)
      #expect(try JSONDecoder().decode(WireForfeitSide.self, from: data) == value)
    }
  }
}
