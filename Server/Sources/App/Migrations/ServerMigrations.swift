import Fluent
import FluentPostgresDriver
import Vapor

public enum ServerMigrations {
  /// Registers the migrations in the order they were added. M7 came after M10; never reorder.
  public static func register(on app: Application) {
    app.migrations.add(
      [
        M1CreateUsers(), M2CreateUserSessions(), M3CreateSeasons(), M4CreateMatches(),
        M5CreateMatchPlayers(), M6CreateMatchTurns(),
        M8AlterUsersForAuth(), M9CreateAuthNoncesAndRevocations(),
        M10CreateDeployGeneration(), M7CreateHallOfFameAndBadges(),
        M13CreatePassTables(), M14CreatePurchaseTransactions(), M15AddHallOfFameStageLook(),
        M16AddV4RulesComputerAndFairPlay(), M17CreateReportCardsAndModeration(),
        M18AddPoliticalParties(), M19AddPartyElectionsAndFriendChallenges(),
        M20PreStoreSecurityAndHardening(), M21PassClaimsAndMastery(),
      ],
      to: .psql
    )
  }
}
