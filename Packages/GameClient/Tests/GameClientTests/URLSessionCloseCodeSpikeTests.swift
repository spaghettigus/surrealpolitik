import CryptoKit
import Foundation
import GameCore
import Network
import Testing
import os

@testable import GameClient

/// Empirical spike proving that both raw `URLSessionWebSocketTask` and the production
/// `URLSessionWebSocketTransport` reliably surface custom RFC-6455 close codes 4001-4005
/// and HTTP 401 upgrade rejections over a real local loopback TCP connection.
@Suite("URLSessionWebSocketTask Custom Close Code Spike")
struct URLSessionCloseCodeSpikeTests {
  @Test(
    "URLSessionWebSocketTask surfaces custom close codes 4001-4005",
    arguments: [
      (UInt16(4001), "roomMoved"),
      (UInt16(4002), "serverDraining"),
      (UInt16(4003), "sessionReplaced"),
      (UInt16(4004), "unauthorized"),
      (UInt16(4005), "protocolError"),
    ]
  )
  func customCloseCodeSurfacesReliably(expectedCode: UInt16, expectedReason: String) async throws {
    let server = try LocalCloseCodeWebSocketServer(
      closeCode: expectedCode,
      closeReason: expectedReason
    )
    let port = try await server.start()
    defer { server.stop() }

    let closeBox = CloseCaptureBox()
    let delegate = SpikeWebSocketDelegate { code, reason in
      closeBox.record(code: code, reason: reason)
    }

    let config = URLSessionConfiguration.ephemeral
    let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
    defer { session.invalidateAndCancel() }

    let url = try #require(URL(string: "ws://127.0.0.1:\(port)/ws"))
    let task = session.webSocketTask(with: url)
    task.resume()

    // Drive the receive loop until the server's Close frame terminates the task.
    do {
      _ = try await task.receive()
    } catch {
      // Expected: URLSessionWebSocketTask throws once the server closes the socket.
    }

    let delegateResult = try await closeBox.waitForClose(timeout: .seconds(5))

    #expect(delegateResult.code.rawValue == Int(expectedCode))
    #expect(delegateResult.reasonText == expectedReason)
    #expect(task.closeCode.rawValue == Int(expectedCode))
    if let taskReason = task.closeReason {
      #expect(String(data: taskReason, encoding: .utf8) == expectedReason)
    }
  }

  @Test(
    "Production URLSessionWebSocketTransport surfaces custom close codes 4001-4005",
    arguments: [
      (UInt16(4001), "roomMoved"),
      (UInt16(4002), "serverDraining"),
      (UInt16(4003), "sessionReplaced"),
      (UInt16(4004), "unauthorized"),
      (UInt16(4005), "protocolError"),
    ]
  )
  func productionTransportSurfacesCustomCloseCodes(
    expectedCode: UInt16,
    expectedReason: String
  ) async throws {
    let server = try LocalCloseCodeWebSocketServer(
      closeCode: expectedCode,
      closeReason: expectedReason
    )
    let port = try await server.start()
    defer { server.stop() }

    let transport = URLSessionWebSocketTransport(configuration: .ephemeral)
    let url = try #require(URL(string: "ws://127.0.0.1:\(port)/ws"))
    let conn = try await transport.connect(url: url, bearerToken: "test-token")

    var receivedClose: (UInt16?, String?)?
    for await event in conn.inbound {
      if case .closed(let code, let reason) = event {
        receivedClose = (code, reason)
        break
      }
    }
    await conn.close(code: 1000, reason: nil)

    let close = try #require(receivedClose)
    #expect(close.0 == expectedCode)
    #expect(close.1 == expectedReason)
  }

  @Test(
    "Production URLSessionWebSocketTransport maps HTTP 401 upgrade rejection to unauthorized",
    .timeLimit(.minutes(1))
  )
  func http401UpgradeRejectionWipesTokenAndStops() async throws {
    let server = try LocalHTTP401UpgradeServer()
    let port = try await server.start()
    defer { server.stop() }

    let tokenStore = InMemoryTokenStore(initialToken: "expired-upgrade-token")
    let transport = URLSessionWebSocketTransport(configuration: .ephemeral)
    let accountClient = AccountHTTPClient(
      baseURL: try #require(URL(string: "http://127.0.0.1:\(port)")),
      transport: URLSessionHTTPTransport(session: URLSession(configuration: .ephemeral)),
      tokenStore: tokenStore
    )
    let client = GameClient(
      websocketURL: try #require(URL(string: "ws://127.0.0.1:\(port)/v1/ws")),
      wsTransport: transport,
      accountClient: accountClient,
      tokenStore: tokenStore
    )

    await client.joinQueue(bases: .uniform(.moderate), look: .boarMagnate)

    var stoppedUnauthorized = false
    var seenEvents: [ClientLinkState] = []
    for await event in client.events {
      if case .linkChanged(let state) = event {
        seenEvents.append(state)
        if state == .stopped(reason: .unauthorized) {
          stoppedUnauthorized = true
          break
        }
        if state == .reconnecting {
          break
        }
      }
    }

    #expect(stoppedUnauthorized, "Expected .stopped(.unauthorized), got \(seenEvents)")
    #expect(await tokenStore.loadToken() == nil)
    #expect(await client.openSocketCount == 0)

    // Close transitions from .stopped(.unauthorized) -> .idle; draining until .idle proves
    // no trailing .connecting was emitted after .stopped(.unauthorized).
    await client.close()
    for await event in client.events {
      if case .linkChanged(let state) = event {
        seenEvents.append(state)
        if state == .idle {
          break
        }
      }
    }
    #expect(
      seenEvents.dropLast().last == .stopped(reason: .unauthorized),
      "Final link state before close() must be .stopped(.unauthorized), got \(seenEvents)"
    )
  }
}

// MARK: - Minimal RFC-6455 Loopback Server (zero external dependencies)

private final class CloseCaptureBox: Sendable {
  struct Result: Sendable {
    let code: URLSessionWebSocketTask.CloseCode
    let reasonText: String?
  }

  private struct State: Sendable {
    var result: Result?
    var waiters: [UUID: CheckedContinuation<Result, any Error>] = [:]
  }

  private let state = OSAllocatedUnfairLock(initialState: State())

  func record(code: URLSessionWebSocketTask.CloseCode, reason: Data?) {
    let captured = Result(
      code: code,
      reasonText: reason.flatMap { String(data: $0, encoding: .utf8) }
    )
    let pending = state.withLock { box -> [CheckedContinuation<Result, any Error>] in
      box.result = captured
      let list = Array(box.waiters.values)
      box.waiters.removeAll()
      return list
    }
    for waiter in pending {
      waiter.resume(returning: captured)
    }
  }

  func waitForClose(timeout: Duration) async throws -> Result {
    if let existing = state.withLock({ $0.result }) {
      return existing
    }
    return try await withThrowingTaskGroup(of: Result.self) { group in
      group.addTask {
        try await self.waitWithCancellation()
      }
      group.addTask {
        try await Task.sleep(for: timeout)
        throw SpikeError.timedOutWaitingForClose
      }
      let first = try await group.next()!
      group.cancelAll()
      return first
    }
  }

  private func waitWithCancellation() async throws -> Result {
    let id = UUID()
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        let immediate: Swift.Result<Result, any Error>? = state.withLock { box in
          if let existing = box.result {
            return .success(existing)
          }
          if Task.isCancelled {
            return .failure(CancellationError())
          }
          box.waiters[id] = continuation
          return nil
        }
        if let immediate {
          continuation.resume(with: immediate)
        }
      }
    } onCancel: {
      let cancelled = state.withLock { box in
        box.waiters.removeValue(forKey: id)
      }
      cancelled?.resume(throwing: CancellationError())
    }
  }
}

private enum SpikeError: Error {
  case timedOutWaitingForClose
  case listenerFailed
  case invalidHandshake
}

private final class SpikeWebSocketDelegate: NSObject, URLSessionWebSocketDelegate, Sendable {
  private let onClose: @Sendable (URLSessionWebSocketTask.CloseCode, Data?) -> Void

  init(onClose: @escaping @Sendable (URLSessionWebSocketTask.CloseCode, Data?) -> Void) {
    self.onClose = onClose
  }

  func urlSession(
    _ session: URLSession,
    webSocketTask: URLSessionWebSocketTask,
    didCloseWith closeCode: URLSessionWebSocketTask.CloseCode,
    reason: Data?
  ) {
    onClose(closeCode, reason)
  }
}

private final class LocalCloseCodeWebSocketServer: Sendable {
  private let listener: NWListener
  private let queue: DispatchQueue
  private let closeCode: UInt16
  private let closeReason: String

  init(closeCode: UInt16, closeReason: String) throws {
    let parameters = NWParameters.tcp
    self.listener = try NWListener(using: parameters, on: .any)
    self.queue = DispatchQueue(label: "com.surrealpolitik.ws-spike.\(closeCode)")
    self.closeCode = closeCode
    self.closeReason = closeReason
  }

  func start() async throws -> UInt16 {
    let code = closeCode
    let reason = closeReason
    let queue = self.queue

    listener.newConnectionHandler = { connection in
      Self.handle(connection: connection, queue: queue, closeCode: code, closeReason: reason)
    }

    return try await withCheckedThrowingContinuation { continuation in
      let resumed = OSAllocatedUnfairLock(initialState: false)
      listener.stateUpdateHandler = { [listener] state in
        switch state {
        case .ready:
          let shouldResume = resumed.withLock { flag -> Bool in
            guard !flag else { return false }
            flag = true
            return true
          }
          if shouldResume {
            if let port = listener.port?.rawValue {
              continuation.resume(returning: port)
            } else {
              continuation.resume(throwing: SpikeError.listenerFailed)
            }
          }
        case .failed(let error):
          let shouldResume = resumed.withLock { flag -> Bool in
            guard !flag else { return false }
            flag = true
            return true
          }
          if shouldResume {
            continuation.resume(throwing: error)
          }
        default:
          break
        }
      }
      listener.start(queue: queue)
    }
  }

  func stop() {
    listener.cancel()
  }

  private static func handle(
    connection: NWConnection,
    queue: DispatchQueue,
    closeCode: UInt16,
    closeReason: String
  ) {
    connection.start(queue: queue)
    receiveHandshake(
      connection: connection,
      buffer: Data(),
      closeCode: closeCode,
      closeReason: closeReason
    )
  }

  private static func receiveHandshake(
    connection: NWConnection,
    buffer: Data,
    closeCode: UInt16,
    closeReason: String
  ) {
    connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) {
      data, _, isComplete, error in
      if error != nil || (isComplete && (data?.isEmpty ?? true)) {
        connection.cancel()
        return
      }
      var nextBuffer = buffer
      if let data {
        nextBuffer.append(data)
      }
      let separator = Data("\r\n\r\n".utf8)
      guard let range = nextBuffer.range(of: separator) else {
        receiveHandshake(
          connection: connection,
          buffer: nextBuffer,
          closeCode: closeCode,
          closeReason: closeReason
        )
        return
      }

      let headerData = nextBuffer.subdata(in: nextBuffer.startIndex..<range.upperBound)
      guard
        let headerString = String(data: headerData, encoding: .utf8),
        let key = extractWebSocketKey(from: headerString)
      else {
        connection.cancel()
        return
      }

      let accept = computeAcceptHeader(for: key)
      let response =
        "HTTP/1.1 101 Switching Protocols\r\n"
        + "Upgrade: websocket\r\n"
        + "Connection: Upgrade\r\n"
        + "Sec-WebSocket-Accept: \(accept)\r\n\r\n"

      let closeFrame = buildCloseFrame(code: closeCode, reason: closeReason)
      var wirePayload = Data(response.utf8)
      wirePayload.append(closeFrame)

      connection.send(
        content: wirePayload,
        completion: .contentProcessed { _ in
          // Give the client a moment to read the close frame before tearing down TCP.
          connection.receive(minimumIncompleteLength: 1, maximumLength: 1024) { _, _, _, _ in
            connection.cancel()
          }
        }
      )
    }
  }

  private static func extractWebSocketKey(from request: String) -> String? {
    for line in request.components(separatedBy: "\r\n") {
      let parts = line.split(separator: ":", maxSplits: 1)
      if parts.count == 2,
        parts[0].trimmingCharacters(in: .whitespaces).caseInsensitiveCompare("Sec-WebSocket-Key")
          == .orderedSame
      {
        return parts[1].trimmingCharacters(in: .whitespaces)
      }
    }
    return nil
  }

  private static func computeAcceptHeader(for key: String) -> String {
    let magic = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
    let digest = Insecure.SHA1.hash(data: Data((key + magic).utf8))
    return Data(digest).base64EncodedString()
  }

  private static func buildCloseFrame(code: UInt16, reason: String) -> Data {
    let reasonBytes = Array(reason.utf8.prefix(123))
    let payloadLength = 2 + reasonBytes.count
    var frame = Data()
    frame.append(0x88)  // FIN = 1, opcode = 0x8 (Close)
    frame.append(UInt8(payloadLength))  // Server frames are unmasked
    frame.append(UInt8((code >> 8) & 0xFF))
    frame.append(UInt8(code & 0xFF))
    frame.append(contentsOf: reasonBytes)
    return frame
  }
}

private final class LocalHTTP401UpgradeServer: Sendable {
  private let listener: NWListener
  private let queue: DispatchQueue

  init() throws {
    self.listener = try NWListener(using: .tcp, on: .any)
    self.queue = DispatchQueue(label: "com.surrealpolitik.ws-401-server")
  }

  func start() async throws -> UInt16 {
    let queue = self.queue
    listener.newConnectionHandler = { connection in
      connection.start(queue: queue)
      Self.respond401(connection: connection, buffer: Data())
    }

    return try await withCheckedThrowingContinuation { continuation in
      let resumed = OSAllocatedUnfairLock(initialState: false)
      listener.stateUpdateHandler = { [listener] state in
        switch state {
        case .ready:
          let shouldResume = resumed.withLock { flag -> Bool in
            guard !flag else { return false }
            flag = true
            return true
          }
          if shouldResume {
            if let port = listener.port?.rawValue {
              continuation.resume(returning: port)
            } else {
              continuation.resume(throwing: SpikeError.listenerFailed)
            }
          }
        case .failed(let error):
          let shouldResume = resumed.withLock { flag -> Bool in
            guard !flag else { return false }
            flag = true
            return true
          }
          if shouldResume {
            continuation.resume(throwing: error)
          }
        default:
          break
        }
      }
      listener.start(queue: queue)
    }
  }

  func stop() {
    listener.cancel()
  }

  private static func respond401(connection: NWConnection, buffer: Data) {
    connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) {
      data, _, isComplete, error in
      if error != nil || (isComplete && (data?.isEmpty ?? true)) {
        connection.cancel()
        return
      }
      var nextBuffer = buffer
      if let data {
        nextBuffer.append(data)
      }
      let separator = Data("\r\n\r\n".utf8)
      guard nextBuffer.range(of: separator) != nil else {
        respond401(connection: connection, buffer: nextBuffer)
        return
      }
      let response =
        "HTTP/1.1 401 Unauthorized\r\n"
        + "Content-Length: 0\r\n"
        + "Connection: close\r\n\r\n"
      connection.send(
        content: Data(response.utf8),
        completion: .contentProcessed { _ in
          connection.cancel()
        }
      )
    }
  }
}
