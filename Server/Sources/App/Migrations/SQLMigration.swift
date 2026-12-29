import FluentPostgresDriver
import Vapor

public enum SQLDatabaseRequired: Error {
  case notSQL
}

/// A migration written as raw SQL, because Fluent's schema builder cannot express partial unique
/// indexes, `CHECK` or `EXCLUDE`. Statements run one at a time inside one transaction.
protocol SQLMigration: AsyncMigration {
  var table: String { get }
  var statements: [String] { get }
  /// Undoes `statements`. Drops `table` unless the migration says otherwise.
  var revertStatements: [String] { get }
}

extension SQLMigration {
  var revertStatements: [String] { ["DROP TABLE IF EXISTS \(table)"] }

  public func prepare(on database: any Database) async throws {
    try await run(statements, on: database)
  }

  public func revert(on database: any Database) async throws {
    try await run(revertStatements, on: database)
  }

  func run(_ statements: [String], on database: any Database) async throws {
    try await database.transaction { transaction in
      guard let sql = transaction as? any SQLDatabase else { throw SQLDatabaseRequired.notSQL }
      for statement in statements {
        try await sql.raw("\(unsafeRaw: statement)").run()
      }
    }
  }
}
