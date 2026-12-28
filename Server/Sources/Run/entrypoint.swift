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
      // Without a command name Vapor serves.
      let command = environment.commandInput.arguments.first ?? "serve"
      try configure(
        app, database: settings,
        startsBackgroundWork: command == "serve" || command.hasPrefix("-"))
      try await app.execute()
    } catch {
      app.logger.report(error: error)
      try await app.asyncShutdown()
      throw error
    }
    try await app.asyncShutdown()
  }
}
