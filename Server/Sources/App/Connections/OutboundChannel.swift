import Foundation
import GameWire

/// The server's sending half of one client connection.
///
/// Closing a channel also ends that connection's incoming stream, so its handler can clean up even
/// when the peer never answers the close.
public protocol OutboundChannel: Sendable {
  var id: UUID { get }
  /// Must not wait for the peer: one stalled client would hold up its opponent's room.
  func send(_ envelope: WireEnvelope<ServerMessage>) async
  func close(code: WireCloseCode) async
}

extension OutboundChannel {
  /// Rooms and the matchmaker leave `seq` at 0; `SequencedChannel` numbers the message.
  func send(_ message: ServerMessage, matchId: UUID? = nil) async {
    await send(WireEnvelope(matchId: matchId, seq: 0, message: message))
  }
}

/// Numbers one connection's messages from 1 and hands them to the transport in that order.
///
/// Rooms, the matchmaker and the connection's own handler all send here concurrently, so numbering
/// and handing over go through one queue: a message can never overtake a lower `seq`.
public actor SequencedChannel: OutboundChannel {
  private enum Item {
    case message(WireEnvelope<ServerMessage>)
    case close(WireCloseCode)
  }

  public nonisolated let id: UUID
  private let transport: any OutboundChannel
  private var nextSeq = 1
  private var queue: [Item] = []
  private var isDraining = false
  public private(set) var isClosed = false

  public init(transport: any OutboundChannel) {
    id = transport.id
    self.transport = transport
  }

  public func send(_ envelope: WireEnvelope<ServerMessage>) async {
    guard !isClosed else { return }
    queue.append(
      .message(
        WireEnvelope(
          protocolVersion: envelope.protocolVersion, matchId: envelope.matchId, seq: nextSeq,
          message: envelope.message)))
    nextSeq += 1
    await drain()
  }

  public func close(code: WireCloseCode) async {
    guard !isClosed else { return }
    isClosed = true
    queue.append(.close(code))
    await drain()
  }

  private func drain() async {
    guard !isDraining else { return }
    isDraining = true
    while !queue.isEmpty {
      switch queue.removeFirst() {
      case .message(let envelope): await transport.send(envelope)
      case .close(let code): await transport.close(code: code)
      }
    }
    isDraining = false
  }
}
