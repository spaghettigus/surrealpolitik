import Foundation
import GameClient
import GameCore
import Testing

/// Proves that a consumer importing ONLY `GameClient` and `GameCore` (without `GameWire`)
/// can use every public domain type without any `GameWire` leakage, and verifies token redaction.
@Suite("GameClient Public Visibility Boundary")
struct VisibilityBoundaryTests {
  @Test("ClientAuthSession redacts sessionToken in description and debugDescription")
  func authSessionRedactsToken() {
    let secretToken = "super-secret-session-token-99999"
    let account = ClientAccount(
      userId: UUID(),
      username: "Ada",
      currentSeasonElo: 1200,
      lifetimeBestElo: 1250,
      consentVersion: 1,
      requiredConsentVersion: 1
    )
    let session = ClientAuthSession(
      sessionToken: secretToken,
      expiresAt: Date(timeIntervalSince1970: 1_800_000_000),
      account: account
    )

    #expect(!String(describing: session).contains(secretToken))
    #expect(!String(reflecting: session).contains(secretToken))
    #expect(session.description.contains("<redacted>"))
    #expect(session.debugDescription.contains("<redacted>"))

    var dumped = ""
    dump(session, to: &dumped)
    #expect(!dumped.contains(secretToken))
    #expect(dumped.contains("<redacted>"))

    let mirrorValues = Mirror(reflecting: session).children.map { String(describing: $0.value) }
    #expect(!mirrorValues.contains { $0.contains(secretToken) })
  }

  @Test("Public types compile cleanly without importing GameWire")
  func publicSurfaceHasNoWireLeakage() {
    let lastMatch = ClientLastMatch(
      matchId: UUID(),
      outcome: .youWon,
      reason: .completed,
      forfeitedBy: nil,
      opponentUsername: "Babbage",
      opponentLook: .vultureSenator,
      yourTotalHalfPoints: 12,
      opponentTotalHalfPoints: 8,
      finishedAt: Date(timeIntervalSince1970: 1_800_000_000)
    )
    let account = ClientAccount(
      userId: UUID(),
      username: "Ada",
      currentSeasonElo: 1200,
      lifetimeBestElo: 1200,
      consentVersion: 1,
      requiredConsentVersion: 1,
      activeMatchId: nil,
      lastMatch: lastMatch
    )
    let queueProgress = ClientQueueProgress(waitSeconds: 5, ratingWindow: 150, queueSize: nil)
    let error = ClientHTTPError.server(
      statusCode: 409,
      code: .usernameTaken,
      retryAfter: nil,
      message: "Taken"
    )
    let link = ClientLinkState.stopped(reason: .sessionReplaced)

    #expect(account.lastMatch?.outcome.visibleOutcome == VisibleMatchOutcome.youWon)
    #expect(queueProgress.waitedMs == 5_000)
    #expect(error != .invalidResponse)
    #expect(link == .stopped(reason: .sessionReplaced))
  }
}
