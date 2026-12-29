import Vapor

/// `Run season-rollover`: the scheduled job that closes an ended quarter.
///
/// It boots without background work, so it claims no deploy generation, which would drain the
/// serving instance, and needs no Apple secrets.
struct SeasonRolloverCommand<C: Clock>: AsyncCommand where C.Duration == Duration {
  struct Signature: CommandSignature {}

  let help = "Closes ended seasons: Hall of Fame, badges and the rating reset."
  let service: SeasonRolloverService
  let clock: C
  let config: ConnectionConfig

  func run(using context: CommandContext, signature: Signature) async throws {
    try await service.runJob(clock: clock, config: config)
  }
}
