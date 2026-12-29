#if DEBUG
  import Foundation
  import GameClient

  /// Debug-only launch arguments for deterministic local simulator testing.
  ///
  /// Wholly enclosed in `#if DEBUG` so Release builds contain zero references to the
  /// local test sign-in flags or client.
  public nonisolated struct DebugTestLaunchArguments: Equatable, Sendable {
    public let testUserHandle: String?
    public let serverURL: URL?

    public init(testUserHandle: String? = nil, serverURL: URL? = nil) {
      self.testUserHandle = testUserHandle
      self.serverURL = serverURL
    }

    public static func fromProcessArguments(
      _ arguments: [String] = ProcessInfo.processInfo.arguments
    ) -> DebugTestLaunchArguments {
      var handle: String?
      var serverURL: URL?

      var index = 0
      while index < arguments.count {
        let arg = arguments[index]
        if arg == "--surrealpolitik-test-user", index + 1 < arguments.count {
          handle = arguments[index + 1]
          index += 2
        } else if arg == "--surrealpolitik-server-url", index + 1 < arguments.count {
          serverURL = URL(string: arguments[index + 1])
          index += 2
        } else {
          index += 1
        }
      }

      return DebugTestLaunchArguments(testUserHandle: handle, serverURL: serverURL)
    }

    public static func websocketURL(from baseURL: URL) -> URL {
      guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
        return baseURL.appendingPathComponent("v1/ws")
      }
      components.scheme = components.scheme == "https" ? "wss" : "ws"
      let trimmedPath = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
      components.path = trimmedPath.isEmpty ? "/v1/ws" : "/\(trimmedPath)/v1/ws"
      return components.url ?? baseURL.appendingPathComponent("v1/ws")
    }
  }

  /// Runs `--surrealpolitik-test-user` sign-in against a local debug server.
  public enum DebugTestLaunchSupport {
    public static func performTestSignInIfConfigured(
      arguments: DebugTestLaunchArguments = .fromProcessArguments(),
      baseURL: URL,
      transport: any HTTPTransport = URLSessionHTTPTransport(),
      tokenStore: any TokenStoring,
      accountModel: AccountSessionModel
    ) async {
      guard let handle = arguments.testUserHandle, !handle.isEmpty else { return }
      let client = DebugTestSignInClient(
        baseURL: baseURL,
        transport: transport,
        tokenStore: tokenStore
      )
      do {
        let session = try await client.signInTestUser(handle: handle, withConsent: true)
        accountModel.applyDebugSignedInSession(session)
      } catch {
        accountModel.reportNotice("Test sign-in failed for \(handle).")
      }
    }
  }
#endif
