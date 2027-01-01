import Foundation
import GameCore
import Vapor

public enum ServerPublicConfigError: Error, Equatable, Sendable {
  case missingAppleTeamIdInProduction
}

/// Public server URL and Universal Link configuration.
public struct ServerPublicConfig: Sendable {
  public static let defaultShareBaseURL = "https://api.surrealpolitik.surrealdente.com"
  /// Non-real placeholder for local dev & tests; production requires `SURREALPOLITIK_APPLE_TEAM_ID`.
  public static let defaultAppleTeamId = "TEAMID0000"
  public static let defaultBundleId = "com.surrealdente.surrealpolitik"

  public let shareBaseURL: String
  public let appleTeamId: String
  public let bundleId: String

  public init(
    shareBaseURL: String = defaultShareBaseURL,
    appleTeamId: String = defaultAppleTeamId,
    bundleId: String = defaultBundleId
  ) {
    self.shareBaseURL = Self.normalizeBaseURL(shareBaseURL)
    self.appleTeamId = appleTeamId
    self.bundleId = bundleId
  }

  public static func fromEnvironment(
    get: (String) -> String? = { Environment.get($0) }
  ) -> ServerPublicConfig {
    let rawShare = nonEmpty(get("SURREALPOLITIK_SHARE_BASE_URL")) ?? defaultShareBaseURL
    let teamId = nonEmpty(get("SURREALPOLITIK_APPLE_TEAM_ID")) ?? defaultAppleTeamId
    let bundleId = nonEmpty(get("SURREALPOLITIK_APPLE_BUNDLE_ID")) ?? defaultBundleId
    return ServerPublicConfig(shareBaseURL: rawShare, appleTeamId: teamId, bundleId: bundleId)
  }

  public func shareURL(for code: String) -> String {
    "\(shareBaseURL)/c/\(code)"
  }

  /// Ensures production boots with an explicit 10-character Apple Team ID rather than the dev placeholder.
  public func validate(for environment: Environment) throws {
    guard environment == .production else { return }
    let validShape =
      appleTeamId.count == 10
      && appleTeamId != Self.defaultAppleTeamId
      && appleTeamId.unicodeScalars.allSatisfy {
        ($0 >= "A" && $0 <= "Z") || ($0 >= "0" && $0 <= "9")
      }
    guard validShape else {
      throw ServerPublicConfigError.missingAppleTeamIdInProduction
    }
  }

  private static func normalizeBaseURL(_ raw: String) -> String {
    var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    while trimmed.hasSuffix("/") {
      trimmed.removeLast()
    }
    return trimmed.isEmpty ? defaultShareBaseURL : trimmed
  }

  private static func nonEmpty(_ value: String?) -> String? {
    guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty
    else { return nil }
    return trimmed
  }
}

/// Zero-DB Universal Link endpoints:
/// - `GET /.well-known/apple-app-site-association`
/// - `GET /c/:code` (1920s Front-Page Gazette invite fallback page; never leaks DB state)
enum UniversalLinkRoutes {
  private struct AASAPayload: Encodable {
    struct AppLinks: Encodable {
      struct Detail: Encodable {
        let appIDs: [String]
        let components: [[String: String]]
      }
      let details: [Detail]
    }
    let applinks: AppLinks
  }

  static func register(on app: Application, publicConfig: ServerPublicConfig) {
    let appID = "\(publicConfig.appleTeamId).\(publicConfig.bundleId)"
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.withoutEscapingSlashes, .sortedKeys]
    let aasaData =
      (try? encoder.encode(
        AASAPayload(
          applinks: .init(
            details: [
              .init(
                appIDs: [appID],
                components: [["/": "/c/*"]]
              )
            ]
          )
        )
      )) ?? Data("{\"applinks\":{\"details\":[]}}".utf8)

    app.get(".well-known", "apple-app-site-association") { _ -> Response in
      var headers = HTTPHeaders()
      headers.contentType = .json
      headers.replaceOrAdd(name: .cacheControl, value: "public, max-age=3600")
      return Response(status: .ok, headers: headers, body: .init(data: aasaData))
    }

    app.get("c", ":code") { request -> Response in
      let rawCode = request.parameters.get("code") ?? ""
      guard let invite = FriendInviteCode(normalizing: rawCode) else {
        return Self.htmlResponse(
          status: .notFound,
          title: "Challenge Dispatch Not Found",
          bodyHTML: """
            <h1>Dispatch Not Found</h1>
            <p class="lead">That challenge code does not match a valid six-character Surrealpolitik dispatch.</p>
            <p class="note">Open <strong>Surrealpolitik: The Debate</strong> on your iPhone or iPad to create a fresh Friend Challenge.</p>
            """
        )
      }
      let formatted = Self.formatCode(invite.value)
      let escapedFormatted = Self.escapeHTML(formatted)
      let escapedCompact = Self.escapeHTML(invite.value)
      return Self.htmlResponse(
        status: .ok,
        title: "Surrealpolitik Challenge \(formatted)",
        bodyHTML: """
          <div class="kicker">SPECIAL ELECTION DISPATCH</div>
          <h1>You Have Been Challenged to a Debate</h1>
          <p class="lead">Enter this six-character code inside <strong>Surrealpolitik: The Debate</strong> on iPhone or iPad:</p>
          <div class="code" aria-label="Challenge code \(escapedCompact)">\(escapedFormatted)</div>
          <p class="note">Open the app, tap <strong>FRIEND</strong>, choose <strong>REDEEM CODE</strong>, and enter <code>\(escapedCompact)</code>.</p>
          <p class="foot"><a href="https://surrealdente.com/surrealpolitik/support/">Support</a> &middot; <a href="https://surrealdente.com/surrealpolitik/privacy/">Privacy</a> &middot; <a href="https://surrealdente.com/surrealpolitik/terms/">Terms</a></p>
          """
      )
    }
  }

  private static func formatCode(_ code: String) -> String {
    guard code.count == 6 else { return code }
    let split = code.index(code.startIndex, offsetBy: 3)
    return "\(code[..<split])-\(code[split...])"
  }

  private static func escapeHTML(_ input: String) -> String {
    var out = ""
    out.reserveCapacity(input.count)
    for scalar in input.unicodeScalars {
      switch scalar {
      case "&": out += "&amp;"
      case "<": out += "&lt;"
      case ">": out += "&gt;"
      case "\"": out += "&quot;"
      case "'": out += "&#39;"
      default: out.unicodeScalars.append(scalar)
      }
    }
    return out
  }

  private static func htmlResponse(
    status: HTTPResponseStatus,
    title: String,
    bodyHTML: String
  ) -> Response {
    let escapedTitle = escapeHTML(title)
    let html = """
      <!doctype html>
      <html lang="en">
      <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width,initial-scale=1">
        <title>\(escapedTitle)</title>
        <style>
          body{margin:0;padding:24px;background:#F6F1E3;color:#1F1A14;font-family:Georgia,serif;display:flex;justify-content:center;align-items:center;min-height:100vh;box-sizing:border-box}
          .card{max-width:460px;width:100%;background:#FCF9F0;border:2px solid #2A231B;padding:28px 24px;box-shadow:0 8px 24px rgba(0,0,0,.08);text-align:center}
          .kicker{font-size:12px;letter-spacing:.18em;color:#7A281E;font-weight:700;border-bottom:2px double #2A231B;padding-bottom:8px;margin-bottom:16px}
          h1{font-size:24px;line-height:1.2;margin:0 0 12px}
          .lead{font-size:16px;line-height:1.45;margin:0 0 18px}
          .code{font-family:ui-monospace,Menlo,monospace;font-size:32px;letter-spacing:.18em;font-weight:700;padding:14px 18px;background:#F1E8D3;border:2px solid #2A231B;display:inline-block;margin:6px 0 18px}
          .note{font-size:14px;line-height:1.5;color:#3E352B;margin:0 0 16px}
          .foot{font-size:12px;color:#5B4F42;border-top:1px solid #C9BCA6;padding-top:12px;margin:0}
          a{color:#7A281E}
        </style>
      </head>
      <body>
        <main class="card">\(bodyHTML)</main>
      </body>
      </html>
      """
    var headers = HTTPHeaders()
    headers.contentType = .html
    headers.replaceOrAdd(
      name: .contentSecurityPolicy,
      value: "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'"
    )
    headers.replaceOrAdd(name: "X-Content-Type-Options", value: "nosniff")
    headers.replaceOrAdd(name: "Referrer-Policy", value: "no-referrer")
    headers.replaceOrAdd(name: .cacheControl, value: "no-store")
    return Response(status: status, headers: headers, body: .init(string: html))
  }
}
