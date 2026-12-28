import GameWire
import NIOCore
import NIOWebSocket

/// Enforces one socket's limits, between the frame decoder and WebSocketKit.
///
/// WebSocketKit answers a size violation with its own close code and never tells the application.
/// Here every violation goes through `close`, so the client reads a `WireCloseCode` and the
/// connection's handler ends. The same place sees every outgoing frame, including the pongs
/// WebSocketKit writes by itself, so it also bounds what a peer that stopped reading can pile up.
///
/// Once a close frame has gone out nothing but the peer's answer passes, and a peer that never
/// answers is cut off after `closeGracePeriod`.
final class WebSocketLimitHandler: ChannelDuplexHandler {
  typealias InboundIn = WebSocketFrame
  typealias InboundOut = WebSocketFrame
  typealias OutboundIn = WebSocketFrame
  typealias OutboundOut = WebSocketFrame

  /// Closes the socket with a close frame. Set as soon as the socket exists, before any frame.
  var close: ((WireCloseCode) -> Void)?

  private let maxMessageBytes: Int
  private let maxFragments: Int
  private let maxPendingBytes: Int
  private let closeGracePeriod: TimeAmount
  /// The unfinished message, or `nil` between messages.
  private var partial: (fragments: Int, bytes: Int)?
  private var pendingBytes = 0
  private var isClosing = false
  private var hardClose: Scheduled<Void>?

  init(config: ConnectionConfig) {
    maxMessageBytes = config.maxFrameSize
    maxFragments = config.maxFragments
    maxPendingBytes = config.maxPendingOutboundBytes
    closeGracePeriod = .milliseconds(Int64(config.closeGracePeriod.wholeMilliseconds))
  }

  // MARK: - Inbound

  func channelRead(context: ChannelHandlerContext, data: NIOAny) {
    let frame = unwrapInboundIn(data)
    guard !isClosing else {
      if frame.opcode == .connectionClose { context.fireChannelRead(data) }
      return
    }
    guard isWithinLimits(frame) else { return violate(.protocolError, context: context) }
    context.fireChannelRead(data)
  }

  private func isWithinLimits(_ frame: WebSocketFrame) -> Bool {
    switch frame.opcode {
    case .text, .binary:
      // A new message may not start inside an unfinished one.
      guard partial == nil else { return false }
      partial = (1, frame.length)
    case .continuation:
      guard let started = partial else { return false }
      partial = (started.fragments + 1, started.bytes + frame.length)
    default:
      return true
    }
    guard let message = partial, message.fragments <= maxFragments,
      message.bytes <= maxMessageBytes
    else { return false }
    if frame.fin { partial = nil }
    return true
  }

  func errorCaught(context: ChannelHandlerContext, error: any Error) {
    // The decoder refuses a single oversize frame, and then everything that follows it.
    let isDecodingError = error is NIOWebSocketError || error is ByteToMessageDecoderError
    guard isDecodingError, context.channel.isActive else {
      return context.fireErrorCaught(error)
    }
    violate(.protocolError, context: context)
  }

  private func violate(_ code: WireCloseCode, context: ChannelHandlerContext) {
    guard !isClosing else { return }
    partial = nil
    close?(code)
    // Sends nothing if the socket was closing already, so do not rely on it to start this.
    beginClosing(context: context)
  }

  // MARK: - Outbound

  func write(context: ChannelHandlerContext, data: NIOAny, promise: EventLoopPromise<Void>?) {
    let frame = unwrapOutboundIn(data)
    guard !isClosing else {
      promise?.fail(ChannelError.ioOnClosedChannel)
      return
    }
    if frame.opcode == .connectionClose {
      beginClosing(context: context)
      return context.write(data, promise: promise)
    }
    // The header counts too: a flood of empty pings would otherwise queue pongs that weigh nothing.
    let bytes = frame.length + 16
    guard pendingBytes + bytes <= maxPendingBytes else {
      promise?.fail(ChannelError.ioOnClosedChannel)
      // The messages it missed are gone, so it has to reconnect for a snapshot.
      return violate(.roomMoved, context: context)
    }
    pendingBytes += bytes
    let written = promise ?? context.eventLoop.makePromise(of: Void.self)
    written.futureResult.assumeIsolated().whenComplete { _ in self.pendingBytes -= bytes }
    context.write(data, promise: written)
  }

  // MARK: - Closing

  private func beginClosing(context: ChannelHandlerContext) {
    guard !isClosing else { return }
    isClosing = true
    let channel = context.channel
    hardClose = context.eventLoop.scheduleTask(in: closeGracePeriod) {
      channel.close(promise: nil)
    }
  }

  func channelInactive(context: ChannelHandlerContext) {
    isClosing = true
    hardClose?.cancel()
    context.fireChannelInactive()
  }
}
