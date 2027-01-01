import Foundation
internal import GameWire
import os

// MARK: - Token Storage

/// Persistent or in-memory bearer session token store.
public protocol TokenStoring: Sendable {
  func loadToken() async throws -> String?
  func saveToken(_ token: String) async throws
  func clearToken() async throws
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
  case unauthorized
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
    var didReceiveDelegateCallback: Bool = false
    var closeCode: UInt16?
    var closeReason: String?
    var httpStatusCode: Int?
    var delegateWaiter: CheckedContinuation<Void, Never>?
  }

  private struct PingState: Sendable {
    var completed: Bool = false
    var continuation: CheckedContinuation<Void, any Error>?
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
        let rawCode = UInt16(exactly: code.rawValue).flatMap { $0 == 0 ? nil : $0 }
        let (shouldYield, waiter) = closeState.withLock {
          state -> (Bool, CheckedContinuation<Void, Never>?) in
          state.didReceiveDelegateCallback = true
          if let rawCode {
            state.closeCode = rawCode
            state.closeReason = reasonText
          }
          let pendingWaiter = state.delegateWaiter
          state.delegateWaiter = nil
          guard !state.didFinish else { return (false, pendingWaiter) }
          state.didFinish = true
          return (true, pendingWaiter)
        }
        waiter?.resume()
        if shouldYield {
          continuation.yield(.closed(code: rawCode, reason: reasonText))
          continuation.finish()
        }
      },
      onComplete: { httpStatus, error in
        let (event, waiter) = closeState.withLock {
          state -> (WebSocketInboundEvent?, CheckedContinuation<Void, Never>?) in
          state.didReceiveDelegateCallback = true
          if let httpStatus {
            state.httpStatusCode = httpStatus
          }
          let pendingWaiter = state.delegateWaiter
          state.delegateWaiter = nil
          guard !state.didFinish else { return (nil, pendingWaiter) }
          state.didFinish = true
          if httpStatus == 401 || state.httpStatusCode == 401
            || httpStatus == 403 || state.httpStatusCode == 403
            || Self.isUnauthorizedError(error)
          {
            let reason =
              (httpStatus == 403 || state.httpStatusCode == 403)
              ? "httpForbidden" : "httpUnauthorized"
            return (
              .closed(code: WireCloseCode.unauthorized.rawValue, reason: reason),
              pendingWaiter
            )
          }
          if let code = state.closeCode {
            return (.closed(code: code, reason: state.closeReason), pendingWaiter)
          }
          if let error {
            return (.failed(error.localizedDescription), pendingWaiter)
          }
          return (.closed(code: nil, reason: nil), pendingWaiter)
        }
        waiter?.resume()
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
          let initialUnauthorized = Self.isHTTPUnauthorized(task: task, error: error)
          let initialCode = UInt16(exactly: task.closeCode.rawValue).flatMap { $0 == 0 ? nil : $0 }

          // If neither an HTTP 401 nor a non-zero close code is visible yet, wait briefly for
          // URLSessionWebSocketDelegate (didCloseWith / didCompleteWithError) to deliver it.
          if !initialUnauthorized && initialCode == nil {
            await Self.waitForDelegateCallback(
              closeState: closeState,
              timeout: .milliseconds(250)
            )
          }

          let finalUnauthorized = Self.isHTTPUnauthorized(task: task, error: error)
          let finalCode = UInt16(exactly: task.closeCode.rawValue).flatMap { $0 == 0 ? nil : $0 }
          let finalReason = task.closeReason.flatMap { String(data: $0, encoding: .utf8) }

          let event: WebSocketInboundEvent? = closeState.withLock { state in
            guard !state.didFinish else { return nil }
            state.didFinish = true
            if finalUnauthorized || state.httpStatusCode == 401 || state.httpStatusCode == 403 {
              let reason = state.httpStatusCode == 403 ? "httpForbidden" : "httpUnauthorized"
              return .closed(
                code: WireCloseCode.unauthorized.rawValue,
                reason: reason
              )
            }
            let resolvedCode = state.closeCode ?? finalCode
            let resolvedReason = state.closeReason ?? finalReason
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

  private static func waitForDelegateCallback(
    closeState: OSAllocatedUnfairLock<CloseInfo>,
    timeout: Duration
  ) async {
    let alreadyDone = closeState.withLock { $0.didReceiveDelegateCallback || $0.didFinish }
    if alreadyDone { return }

    await withTaskGroup(of: Void.self) { group in
      group.addTask {
        await withTaskCancellationHandler {
          await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            let shouldResumeNow = closeState.withLock { state -> Bool in
              if state.didReceiveDelegateCallback || state.didFinish || Task.isCancelled {
                return true
              }
              state.delegateWaiter = cont
              return false
            }
            if shouldResumeNow {
              cont.resume()
            }
          }
        } onCancel: {
          let waiter = closeState.withLock { state -> CheckedContinuation<Void, Never>? in
            let w = state.delegateWaiter
            state.delegateWaiter = nil
            return w
          }
          waiter?.resume()
        }
      }
      group.addTask {
        try? await Task.sleep(for: timeout)
      }
      _ = await group.next()
      group.cancelAll()
    }
  }

  func send(text: String) async throws {
    do {
      try await task.send(.string(text))
    } catch {
      if Self.isHTTPUnauthorized(task: task, error: error) {
        throw WebSocketTransportError.unauthorized
      }
      throw WebSocketTransportError.sendFailed(error.localizedDescription)
    }
  }

  private static func isHTTPUnauthorized(task: URLSessionTask, error: (any Error)?) -> Bool {
    if let status = (task.response as? HTTPURLResponse)?.statusCode,
      status == 401 || status == 403
    {
      return true
    }
    return isUnauthorizedError(error)
  }

  private static func isUnauthorizedError(_ error: (any Error)?) -> Bool {
    guard let error else { return false }
    if let urlError = error as? URLError, urlError.code == .userAuthenticationRequired {
      return true
    }
    let nsError = error as NSError
    if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorUserAuthenticationRequired {
      return true
    }
    if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError,
      underlying.domain == NSURLErrorDomain
        && underlying.code == NSURLErrorUserAuthenticationRequired
    {
      return true
    }
    return false
  }

  func sendPing() async throws {
    let pingState = OSAllocatedUnfairLock(initialState: PingState())
    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, any Error>) in
        let cancelledEarly = pingState.withLock { state -> Bool in
          if state.completed || Task.isCancelled {
            state.completed = true
            return true
          }
          state.continuation = cont
          return false
        }
        if cancelledEarly {
          cont.resume(throwing: CancellationError())
          return
        }
        task.sendPing { error in
          let pending = pingState.withLock { state -> CheckedContinuation<Void, any Error>? in
            guard !state.completed else { return nil }
            state.completed = true
            let c = state.continuation
            state.continuation = nil
            return c
          }
          guard let pending else { return }
          if let error {
            pending.resume(
              throwing: WebSocketTransportError.pingFailed(error.localizedDescription)
            )
          } else {
            pending.resume()
          }
        }
      }
    } onCancel: {
      let pending = pingState.withLock { state -> CheckedContinuation<Void, any Error>? in
        guard !state.completed else { return nil }
        state.completed = true
        let c = state.continuation
        state.continuation = nil
        return c
      }
      pending?.resume(throwing: CancellationError())
    }
  }

  func close(code: UInt16?, reason: String?) async {
    let closeCode =
      code.flatMap { URLSessionWebSocketTask.CloseCode(rawValue: Int($0)) } ?? .normalClosure
    let reasonData = reason.map { Data($0.utf8) }
    let (shouldFinish, waiter) = closeState.withLock {
      state -> (Bool, CheckedContinuation<Void, Never>?) in
      let pendingWaiter = state.delegateWaiter
      state.delegateWaiter = nil
      guard !state.didFinish else { return (false, pendingWaiter) }
      state.didFinish = true
      return (true, pendingWaiter)
    }
    waiter?.resume()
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
  private let onComplete: @Sendable (Int?, (any Error)?) -> Void

  init(
    onClose: @escaping @Sendable (URLSessionWebSocketTask.CloseCode, Data?) -> Void,
    onComplete: @escaping @Sendable (Int?, (any Error)?) -> Void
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
    let statusCode = (task.response as? HTTPURLResponse)?.statusCode
    onComplete(statusCode, error)
  }
}
