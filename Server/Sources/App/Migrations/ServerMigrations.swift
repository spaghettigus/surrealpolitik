import Fluent
import FluentPostgresDriver
import Vapor

public enum ServerMigrations {
  /// Registers M1-M6 and M8-M10 in dependency order (M7 is reserved for Phase 8).
  public static func register(on app: Application) {
    app.migrations.add(
      [
        M1CreateUsers(), M2CreateUserSessions(), M3CreateSeasons(), M4CreateMatches(),
        M5CreateMatchPlayers(), M6CreateMatchTurns(),
        M8AlterUsersForAuth(), M9CreateAuthNoncesAndRevocations(),
        M10CreateDeployGeneration(),
      ],
      to: .psql
    )
  }
}
