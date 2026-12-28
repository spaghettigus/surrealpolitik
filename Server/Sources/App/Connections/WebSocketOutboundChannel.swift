import Foundation
import GameWire
import Logging
import NIOCore
import WebSocketKit

/// Sends wire envelopes over a Vapor `WebSocket` as JSON text frames.
public struct WebSocketOutboundChannel: OutboundChannel {
  public let id = UUID()
  private let socket: WebSocket
  private let incoming: AsyncStream<String>.Continuation
  private let logger: Logger

  init(socket: WebSocket, incoming: AsyncStream<String>.Continuation, logger: Logger) {
    self.socket = socket
    self.incoming = incoming
    self.logger = logger
  }

  public func send(_ envelope: WireEnvelope<ServerMessage>) async {
    do {
      let data = try JSONEncoder().encode(envelope)
      let written = socket.eventLoop.makePromise(of: Void.self)
      report(written.futureResult, "send \(envelope.message.type)")
      socket.send(String(decoding: data, as: UTF8.self), promise: written)
    } catch {
      // The client would wait on a message that never comes, so have it reconnect for a snapshot.
      logger.error("Could not encode \(envelope.message.type): \(String(reflecting: error))")
      shut(code: .roomMoved)
    }
  }

  public func close(code: WireCloseCode) async {
    shut(code: code)
  }

  func ping() {
    let written = socket.eventLoop.makePromise(of: Void.self)
    report(written.futureResult, "ping")
    socket.sendPing(promise: written)
  }

  /// Callable from the socket's own synchronous callbacks.
  func shut(code: WireCloseCode) {
    incoming.finish()
    guard !socket.isClosed else { return }
    let closed = socket.eventLoop.makePromise(of: Void.self)
    report(closed.futureResult, "close \(code.rawValue)")
    socket.close(code: .unknown(code.rawValue), promise: closed)
    // WebSocketKit waits for the peer's close frame; its own ping timeout drops a dead peer.
    socket.pingInterval = .seconds(5)
  }

  private func report(_ result: EventLoopFuture<Void>, _ action: String) {
    // A write after the peer has gone is ordinary; the disconnect itself is handled elsewhere.
    result.whenFailure { [logger, socket] error in
      logger.log(
        level: socket.isClosed ? .debug : .warning,
        "WebSocket \(action) failed: \(String(reflecting: error))")
    }
  }
}
