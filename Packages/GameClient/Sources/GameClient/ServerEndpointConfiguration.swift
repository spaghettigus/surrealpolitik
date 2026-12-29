import Foundation

/// Resolves the HTTP API base URL and matching WebSocket endpoint for the Surrealpolitik server.
public nonisolated struct ServerEndpointConfiguration: Equatable, Sendable {
  public static let defaultProductionURL = URL(
    string: "https://api.surrealpolitik.surrealdente.com"
  )!

  public let httpBaseURL: URL
  public let websocketURL: URL

  public init(httpBaseURL: URL) {
    let normalized = Self.normalizeBaseURL(httpBaseURL)
    self.httpBaseURL = normalized
    self.websocketURL = Self.websocketURL(from: normalized)
  }

  /// Resolves the active server endpoint in priority order:
  /// 1. `debugOverrideURL` (from `#if DEBUG` launch arguments)
  /// 2. `infoPlistValue` (from `SURREALPOLITIK_SERVER_URL` in `Info.plist` / `Local.xcconfig`)
  /// 3. `defaultURL` (production fallback)
  ///
  /// When `allowCleartextHTTP` is `false` (Release builds), any non-HTTPS URL is rejected and
  /// falls back to `defaultURL`.
  public static func resolve(
    infoPlistValue: String?,
    debugOverrideURL: URL? = nil,
    defaultURL: URL = defaultProductionURL,
    allowCleartextHTTP: Bool = false
  ) -> ServerEndpointConfiguration {
    if let debugOverrideURL, isAllowed(debugOverrideURL, allowCleartextHTTP: allowCleartextHTTP) {
      return ServerEndpointConfiguration(httpBaseURL: debugOverrideURL)
    }

    if let parsed = parseInfoPlistURL(infoPlistValue),
      isAllowed(parsed, allowCleartextHTTP: allowCleartextHTTP)
    {
      return ServerEndpointConfiguration(httpBaseURL: parsed)
    }

    return ServerEndpointConfiguration(httpBaseURL: defaultURL)
  }

  /// Derives the `/v1/ws` WebSocket URL matching `httpBaseURL` (`https` -> `wss`, `http` -> `ws`).
  public static func websocketURL(from httpBaseURL: URL) -> URL {
    let normalized = normalizeBaseURL(httpBaseURL)
    guard var components = URLComponents(url: normalized, resolvingAgainstBaseURL: false) else {
      return normalized.appending(path: "v1/ws")
    }
    if components.scheme?.lowercased() == "https" {
      components.scheme = "wss"
    } else if components.scheme?.lowercased() == "http" {
      components.scheme = "ws"
    }
    let trimmedPath = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    components.path = trimmedPath.isEmpty ? "/v1/ws" : "/\(trimmedPath)/v1/ws"
    return components.url ?? normalized.appending(path: "v1/ws")
  }

  private static func parseInfoPlistURL(_ rawValue: String?) -> URL? {
    guard let rawValue else { return nil }
    let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, !trimmed.contains("$("), !trimmed.contains("${") else {
      return nil
    }
    return URL(string: trimmed)
  }

  private static func isAllowed(_ url: URL, allowCleartextHTTP: Bool) -> Bool {
    guard let scheme = url.scheme?.lowercased(), let host = url.host(), !host.isEmpty else {
      return false
    }
    if scheme == "https" {
      return true
    }
    if scheme == "http" {
      return allowCleartextHTTP
    }
    return false
  }

  private static func normalizeBaseURL(_ url: URL) -> URL {
    guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
      return url
    }
    let trimmedPath = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    components.path = trimmedPath.isEmpty ? "" : "/\(trimmedPath)"
    return components.url ?? url
  }
}
