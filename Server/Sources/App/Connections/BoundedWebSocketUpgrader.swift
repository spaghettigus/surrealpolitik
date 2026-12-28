import GameWire
import NIOCore
import NIOHTTP1
import NIOWebSocket
import Vapor

/// Upgrades a request to a socket held to `WebSocketLimitHandler`'s limits. Vapor's own upgrader
/// bounds a single frame but not a message sent in fragments, which it would buffer without limit.
struct BoundedWebSocketUpgrader: Upgrader {
  let config: ConnectionConfig
  /// Called on the socket's event loop before any frame is read, so callbacks set here miss none.
  /// Returns how to close the socket when it breaks a limit.
  let onUpgrade: @Sendable (WebSocket) -> (WireCloseCode) -> Void

  func applyUpgrade(req: Request, res: Response) -> any HTTPServerProtocolUpgrader {
    NIOWebSocketServerUpgrader(
      maxFrameSize: config.maxFrameSize, automaticErrorHandling: false,
      shouldUpgrade: { channel, _ in channel.eventLoop.makeSucceededFuture([:]) },
      upgradePipelineHandler: { channel, _ in
        channel.eventLoop.makeCompletedFuture { () throws -> NIOLoopBound<WebSocketLimitHandler> in
          let limits = WebSocketLimitHandler(config: config)
          try channel.pipeline.syncOperations.addHandler(limits)
          return NIOLoopBound(limits, eventLoop: channel.eventLoop)
        }.flatMap { limits in
          WebSocket.server(on: channel) { limits.value.close = onUpgrade($0) }
        }
      })
  }
}
