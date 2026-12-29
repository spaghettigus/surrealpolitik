import Foundation
import GameClient
import Testing

@Suite("ServerEndpointConfiguration")
struct ServerEndpointConfigurationTests {
  @Test("Defaults to production domain and derived wss endpoint when no overrides exist")
  func defaultsToProduction() {
    let config = ServerEndpointConfiguration.resolve(infoPlistValue: nil)
    #expect(config.httpBaseURL.absoluteString == "https://api.surrealpolitik.surrealdente.com")
    #expect(
      config.websocketURL.absoluteString == "wss://api.surrealpolitik.surrealdente.com/v1/ws"
    )
  }

  @Test("Uses Cloud Run or staging HTTPS override from Info.plist and strips trailing slashes")
  func usesInfoPlistOverride() {
    let runConfig = ServerEndpointConfiguration.resolve(
      infoPlistValue: "  https://surrealpolitik-server-abc123-uc.a.run.app/  "
    )
    #expect(
      runConfig.httpBaseURL.absoluteString == "https://surrealpolitik-server-abc123-uc.a.run.app")
    #expect(
      runConfig.websocketURL.absoluteString
        == "wss://surrealpolitik-server-abc123-uc.a.run.app/v1/ws"
    )

    let stagingConfig = ServerEndpointConfiguration.resolve(
      infoPlistValue: "https://api.staging.surrealpolitik.surrealdente.com"
    )
    #expect(
      stagingConfig.httpBaseURL.absoluteString
        == "https://api.staging.surrealpolitik.surrealdente.com"
    )
    #expect(
      stagingConfig.websocketURL.absoluteString
        == "wss://api.staging.surrealpolitik.surrealdente.com/v1/ws"
    )
  }

  @Test("Unexpanded xcconfig placeholders, blank strings, and invalid URLs fall back safely")
  func invalidInfoPlistValuesFallBack() {
    for raw in [
      "", "   ", "$(SURREALPOLITIK_SERVER_URL)", "${SURREALPOLITIK_SERVER_URL}", "not a url",
      "ftp://example.com",
    ] {
      let config = ServerEndpointConfiguration.resolve(infoPlistValue: raw)
      #expect(config.httpBaseURL == ServerEndpointConfiguration.defaultProductionURL)
      #expect(
        config.websocketURL.absoluteString == "wss://api.surrealpolitik.surrealdente.com/v1/ws"
      )
    }
  }

  @Test("Rejects cleartext HTTP in Release mode but allows loopback HTTP when enabled in Debug")
  func cleartextHTTPPolicy() {
    let releaseConfig = ServerEndpointConfiguration.resolve(
      infoPlistValue: "http://127.0.0.1:8080",
      allowCleartextHTTP: false
    )
    #expect(releaseConfig.httpBaseURL == ServerEndpointConfiguration.defaultProductionURL)

    let debugConfig = ServerEndpointConfiguration.resolve(
      infoPlistValue: "http://127.0.0.1:8080",
      allowCleartextHTTP: true
    )
    #expect(debugConfig.httpBaseURL.absoluteString == "http://127.0.0.1:8080")
    #expect(debugConfig.websocketURL.absoluteString == "ws://127.0.0.1:8080/v1/ws")
  }

  @Test("Debug launch argument overrides Info.plist value")
  func debugLaunchOverrideWins() {
    let config = ServerEndpointConfiguration.resolve(
      infoPlistValue: "https://api.staging.surrealpolitik.surrealdente.com",
      debugOverrideURL: URL(string: "http://127.0.0.1:8081/"),
      allowCleartextHTTP: true
    )
    #expect(config.httpBaseURL.absoluteString == "http://127.0.0.1:8081")
    #expect(config.websocketURL.absoluteString == "ws://127.0.0.1:8081/v1/ws")
  }
}
