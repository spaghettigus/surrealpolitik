import Fluent

/// Numbers server boots, so a newer instance can tell every older one to hand over.
public struct M10CreateDeployGeneration: SQLMigration {
  public init() {}

  let table = "server_deploy_generation"

  let statements = [
    """
    CREATE SEQUENCE IF NOT EXISTS server_deploy_generation START WITH 1 INCREMENT BY 1 NO CYCLE
    """
  ]

  public func revert(on database: any Database) async throws {
    try await run(["DROP SEQUENCE IF EXISTS server_deploy_generation"], on: database)
  }
}
