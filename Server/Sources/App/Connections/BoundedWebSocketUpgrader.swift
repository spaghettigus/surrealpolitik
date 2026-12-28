import NIOCore
import NIOHTTP1
import NIOWebSocket
import Vapor

/// Vapor's upgrader bounds a single frame but not a message sent in fragments, which it would
/// buffer without limit. This one applies the same bound to both, and caps the fragment count
/// because empty fragments never reach a size limit.
struct BoundedWebSocketUpgrader: Upgrader {
  let maxMessageSize: Int
  /// Called on the socket's event loop before any frame is read, so callbacks set here miss none.
  let onUpgrade: @Sendable (WebSocket) -> Void

  func applyUpgrade(req: Request, res: Response) -> any HTTPServerProtocolUpgrader {
    NIOWebSocketServerUpgrader(
      maxFrameSize: maxMessageSize, automaticErrorHandling: false,
      shouldUpgrade: { channel, _ in channel.eventLoop.makeSucceededFuture([:]) },
      upgradePipelineHandler: { channel, _ in
        var configuration = WebSocket.Configuration()
        configuration.maxAccumulatedFrameSize = maxMessageSize
        configuration.maxAccumulatedFrameCount = 64
        return WebSocket.server(on: channel, config: configuration, onUpgrade: onUpgrade)
      })
  }
}
