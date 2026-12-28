import App
import Vapor

@main
enum Entrypoint {
  static func main() async throws {
    var environment = try Environment.detect()
    try LoggingSystem.bootstrap(from: &environment)
    let app = try await Application.make(environment)
    do {
      try DatabaseSettings.fromEnvironment(for: environment, defaultName: "surrealpolitik_dev")
        .register(on: app)
      ServerMigrations.register(on: app)
      try await app.execute()
    } catch {
      app.logger.report(error: error)
      try await app.asyncShutdown()
      throw error
    }
    try await app.asyncShutdown()
  }
}
