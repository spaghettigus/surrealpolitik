import App
import Vapor

@main
enum Entrypoint {
  static func main() async throws {
    var environment = try Environment.detect()
    try LoggingSystem.bootstrap(from: &environment)
    let app = try await Application.make(environment)
    do {
      let settings = try DatabaseSettings.fromEnvironment(
        for: environment, defaultName: "surrealpolitik_dev")
      let arguments = environment.commandInput.arguments
      let isServing = LaunchArguments.serves(arguments)
      if isServing,
        let port = try LaunchArguments.port(
          environment: Environment.get("PORT"), arguments: arguments)
      {
        app.http.server.configuration.port = port
      }
      try configure(app, database: settings, startsBackgroundWork: isServing)
      try await app.execute()
    } catch {
      app.logger.report(error: error)
      try await app.asyncShutdown()
      throw error
    }
    try await app.asyncShutdown()
  }
}
