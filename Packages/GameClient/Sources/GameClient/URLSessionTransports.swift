import Foundation
import os

// MARK: - Token Storage

/// Persistent or in-memory bearer session token store.
public protocol TokenStoring: Sendable {
  func loadToken() async -> String?
  func saveToken(_ token: String) async
  func clearToken() async
}

/// Simple actor-backed in-memory token store for tests and ephemeral sessions.
public actor InMemoryTokenStore: TokenStoring {
  private var token: String?

  public init(initialToken: String? = nil) {
    self.token = initialToken
  }

  public func loadToken() -> String? {
    token
  }

  public func saveToken(_ token: String) {
    self.token = token
  }

  public func clearToken() {
    self.token = nil
  }
}

// MARK: - HTTP Transport

public struct HTTPResponse: Equatable, Sendable {
  public let statusCode: Int
  public let body: Data
  public let headers: [String: String]

  public init(statusCode: Int, body: Data, headers: [String: String] = [:]) {
    self.statusCode = statusCode
    self.body = body
    self.headers = headers
  }
}

public protocol HTTPTransport: Sendable {
  func send(_ request: URLRequest) async throws -> HTTPResponse
}

public struct URLSessionHTTPTransport: HTTPTransport {
  private let session: URLSession

  public init(session: URLSession = .shared) {
    self.session = session
  }

  public func send(_ request: URLRequest) async throws -> HTTPResponse {
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else {
      throw ClientHTTPError.invalidResponse
    }
    var headers: [String: String] = [:]
    for (key, value) in http.allHeaderFields {
      if let k = key as? String, let v = value as? String {
        headers[k] = v
      }
    }
    return HTTPResponse(statusCode: http.statusCode, body: data, headers: headers)
  }
}

// MARK: - WebSocket Transport

public enum WebSocketInboundEvent: Sendable {
  case text(String, receivedAt: ContinuousClock.Instant)
  case data(Data, receivedAt: ContinuousClock.Instant)
  case closed(code: UInt16?, reason: String?)
  case failed(String)
}

public protocol WebSocketConnection: Sendable {
  var inbound: AsyncStream<WebSocketInboundEvent> { get }
  func send(text: String) async throws
  func sendPing() async throws
  func close(code: UInt16?, reason: String?) async
}

public protocol WebSocketTransport: Sendable {
  func connect(url: URL, bearerToken: String) async throws -> any WebSocketConnection
}

public enum WebSocketTransportError: Error, Equatable, Sendable {
  case pingFailed(String)
  case sendFailed(String)
  case connectionClosed
}

/// Production `WebSocketTransport` backed by Apple's `URLSessionWebSocketTask`.
///
/// Captures `ContinuousClock.now` inside the single receive loop on frame arrival
/// before any JSON decoding or actor hop.
public final class URLSessionWebSocketTransport: WebSocketTransport, Sendable {
  private let configuration: URLSessionConfiguration

  public init(configuration: URLSessionConfiguration = .default) {
    self.configuration = configuration
  }

  public func connect(url: URL, bearerToken: String) async throws -> any WebSocketConnection {
    var request = URLRequest(url: url)
    request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
    return URLSessionWebSocketConnection(configuration: configuration, request: request)
  }
}

private final class URLSessionWebSocketConnection: WebSocketConnection, Sendable {
  private struct CloseInfo: Sendable {
    var didFinish: Bool = false
    var closeCode: UInt16?
    var closeReason: String?
  }

  let inbound: AsyncStream<WebSocketInboundEvent>

  private let session: URLSession
  private let task: URLSessionWebSocketTask
  private let continuation: AsyncStream<WebSocketInboundEvent>.Continuation
  private let closeState = OSAllocatedUnfairLock(initialState: CloseInfo())
  private let readerTask: OSAllocatedUnfairLock<Task<Void, Never>?> = OSAllocatedUnfairLock(
    initialState: nil
  )

  init(configuration: URLSessionConfiguration, request: URLRequest) {
    let (stream, continuation) = AsyncStream.makeStream(of: WebSocketInboundEvent.self)
    self.inbound = stream
    self.continuation = continuation

    let closeState = self.closeState
    let delegate = WebSocketDelegateProxy(
      onClose: { code, reason in
        let reasonText = reason.flatMap { String(data: $0, encoding: .utf8) }
        let shouldYield = closeState.withLock { state -> Bool in
          state.closeCode = UInt16(exactly: code.rawValue)
          state.closeReason = reasonText
          guard !state.didFinish else { return false }
          state.didFinish = true
          return true
        }
        if shouldYield {
          continuation.yield(.closed(code: UInt16(exactly: code.rawValue), reason: reasonText))
          continuation.finish()
        }
      },
      onComplete: { error in
        let event: WebSocketInboundEvent? = closeState.withLock { state in
          guard !state.didFinish else { return nil }
          state.didFinish = true
          if let code = state.closeCode {
            return .closed(code: code, reason: state.closeReason)
          }
          if let error {
            return .failed(error.localizedDescription)
          }
          return .closed(code: nil, reason: nil)
        }
        if let event {
          continuation.yield(event)
          continuation.finish()
        }
      }
    )

    let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
    let task = session.webSocketTask(with: request)
    self.session = session
    self.task = task

    let receiveLoop = Task { [task, closeState, continuation] in
      while !Task.isCancelled {
        do {
          let message = try await task.receive()
          // Capture monotonic arrival timestamp immediately before any decode or actor hop.
          let receivedAt = ContinuousClock.now
          switch message {
          case .string(let text):
            continuation.yield(.text(text, receivedAt: receivedAt))
          case .data(let data):
            continuation.yield(.data(data, receivedAt: receivedAt))
          @unknown default:
            break
          }
        } catch {
          let code = UInt16(exactly: task.closeCode.rawValue)
          let reason = task.closeReason.flatMap { String(data: $0, encoding: .utf8) }
          let event: WebSocketInboundEvent? = closeState.withLock { state in
            guard !state.didFinish else { return nil }
            state.didFinish = true
            let resolvedCode = state.closeCode ?? (code == 0 ? nil : code)
            let resolvedReason = state.closeReason ?? reason
            if let resolvedCode {
              return .closed(code: resolvedCode, reason: resolvedReason)
            }
            return .failed(error.localizedDescription)
          }
          if let event {
            continuation.yield(event)
            continuation.finish()
          }
          break
        }
      }
    }

    readerTask.withLock { $0 = receiveLoop }
    task.resume()
  }

  func send(text: String) async throws {
    do {
      try await task.send(.string(text))
    } catch {
      throw WebSocketTransportError.sendFailed(error.localizedDescription)
    }
  }

  func sendPing() async throws {
    try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, any Error>) in
      task.sendPing { error in
        if let error {
          cont.resume(throwing: WebSocketTransportError.pingFailed(error.localizedDescription))
        } else {
          cont.resume()
        }
      }
    }
  }

  func close(code: UInt16?, reason: String?) async {
    let closeCode =
      code.flatMap { URLSessionWebSocketTask.CloseCode(rawValue: Int($0)) } ?? .normalClosure
    let reasonData = reason.map { Data($0.utf8) }
    let shouldFinish = closeState.withLock { state -> Bool in
      guard !state.didFinish else { return false }
      state.didFinish = true
      return true
    }
    readerTask.withLock { task -> Task<Void, Never>? in
      let existing = task
      task = nil
      return existing
    }?.cancel()
    task.cancel(with: closeCode, reason: reasonData)
    session.invalidateAndCancel()
    if shouldFinish {
      continuation.finish()
    }
  }
}

private final class WebSocketDelegateProxy: NSObject, URLSessionWebSocketDelegate, Sendable {
  private let onClose: @Sendable (URLSessionWebSocketTask.CloseCode, Data?) -> Void
  private let onComplete: @Sendable ((any Error)?) -> Void

  init(
    onClose: @escaping @Sendable (URLSessionWebSocketTask.CloseCode, Data?) -> Void,
    onComplete: @escaping @Sendable ((any Error)?) -> Void
  ) {
    self.onClose = onClose
    self.onComplete = onComplete
  }

  func urlSession(
    _ session: URLSession,
    webSocketTask: URLSessionWebSocketTask,
    didCloseWith closeCode: URLSessionWebSocketTask.CloseCode,
    reason: Data?
  ) {
    onClose(closeCode, reason)
  }

  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    didCompleteWithError error: (any Error)?
  ) {
    onComplete(error)
  }
}
