import Foundation
import Vapor

/// Operator CLI (`Run moderation --action <list-reports|suspend|unsuspend|list-dead-letters|replay-revocations>`).
///
/// Runs without background work (`LaunchArguments.serves == false`), so it never claims a deploy
/// generation or drains the serving Cloud Run instance.
struct ModerationCommand: AsyncCommand {
  struct Signature: CommandSignature {
    @Option(
      name: "action",
      help: "Action: list-reports, suspend, unsuspend, list-dead-letters, replay-revocations"
    )
    var action: String?

    @Option(name: "user-id", help: "Target user UUID (for suspend/unsuspend)")
    var userId: String?

    @Option(
      name: "subject-hmac", help: "Target 64-char hex subject HMAC (survives account deletion)")
    var subjectHMAC: String?

    @Option(name: "reason", help: "Moderation reason (required for suspend)")
    var reason: String?

    @Option(name: "hours", help: "Optional suspension duration in hours (omit for permanent)")
    var hours: Int?

    @Option(name: "limit", help: "Row limit for list commands (default 50)")
    var limit: Int?

    @Option(name: "revocation-id", help: "Optional single revocation UUID to replay")
    var revocationId: String?
  }

  let help =
    "Inspect player reports, suspend/unsuspend abusive accounts, and replay dead-lettered Apple revocations."
  let store: any MatchStore
  let subjectHMAC: (@Sendable (String) -> Data)?

  init(store: any MatchStore, subjectHMAC: (@Sendable (String) -> Data)? = nil) {
    self.store = store
    self.subjectHMAC = subjectHMAC
  }

  func run(using context: CommandContext, signature: Signature) async throws {
    guard
      let action = signature.action?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
      !action.isEmpty
    else {
      throw Abort(
        .badRequest,
        reason:
          "Specify --action (list-reports|suspend|unsuspend|list-dead-letters|replay-revocations).")
    }

    let limit = min(max(1, signature.limit ?? 50), 500)
    switch action {
    case "list-reports":
      let reports = try await store.listPlayerReports(limit: limit)
      if reports.isEmpty {
        context.console.print("No player reports found.")
        return
      }
      for r in reports {
        let target =
          r.reportedUserId?.uuidString ?? "DELETED(\(r.reportedUsernameSnapshot ?? "unknown"))"
        let hmac = r.reportedSubjectHMACHex ?? "-"
        let details = r.details ?? ""
        context.console.print(
          "\(r.createdAt.ISO8601Format()) | id=\(r.id) | target=\(target) | hmac=\(hmac) | reason=\(r.reason) | details=\(details)"
        )
      }

    case "suspend":
      let reason = signature.reason?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      guard !reason.isEmpty else {
        throw Abort(.badRequest, reason: "--reason is required for suspend.")
      }
      if let hours = signature.hours, hours <= 0 {
        throw Abort(
          .badRequest,
          reason: "--hours must be a positive integer (omit --hours for a permanent suspension).")
      }
      if let computeHMAC = subjectHMAC {
        _ = try await store.backfillMissingAppleSubHMACs(computeHMAC: computeHMAC)
      }
      let (hmac, _) = try await resolveTarget(
        userId: signature.userId, subjectHMACHex: signature.subjectHMAC)
      let expiresAt: Date? = signature.hours.map { h in
        Date().addingTimeInterval(TimeInterval(h * 3_600))
      }
      // `suspendSubject` atomically revokes sessions and broadcasts `suspend|<userId>` via NOTIFY.
      try await store.suspendSubject(subjectHMAC: hmac, reason: reason, expiresAt: expiresAt)
      context.console.print(
        "Suspended subject \(hmac.map { String(format: "%02x", $0) }.joined())"
          + (expiresAt.map { " until \($0.ISO8601Format())" } ?? " permanently")
      )

    case "unsuspend":
      if let computeHMAC = subjectHMAC {
        _ = try await store.backfillMissingAppleSubHMACs(computeHMAC: computeHMAC)
      }
      let (hmac, _) = try await resolveTarget(
        userId: signature.userId, subjectHMACHex: signature.subjectHMAC)
      let lifted = try await store.unsuspendSubject(subjectHMAC: hmac)
      context.console.print(
        lifted ? "Suspension lifted." : "No active suspension found for subject.")

    case "list-dead-letters":
      let rows = try await store.listDeadLetterAppleRevocations(limit: limit)
      if rows.isEmpty {
        context.console.print("No dead-lettered Apple revocations.")
        return
      }
      for row in rows {
        context.console.print(
          "\(row.deadLetteredAt.ISO8601Format()) | id=\(row.id) | attempts=\(row.attempts) | reason=\(row.reason ?? "-")"
        )
      }

    case "replay-revocations":
      let targetId: UUID?
      if let raw = signature.revocationId {
        guard let parsed = UUID(uuidString: raw) else {
          throw Abort(.badRequest, reason: "Invalid --revocation-id UUID.")
        }
        targetId = parsed
      } else {
        targetId = nil
      }
      let replayed = try await store.replayDeadLetterAppleRevocations(id: targetId)
      context.console.print("Re-queued \(replayed) dead-lettered Apple revocation(s) for retry.")

    default:
      throw Abort(.badRequest, reason: "Unknown moderation action: \(action)")
    }
  }

  private func resolveTarget(
    userId rawUserId: String?, subjectHMACHex: String?
  ) async throws -> (Data, UUID?) {
    if let rawHex = subjectHMACHex?.trimmingCharacters(in: .whitespacesAndNewlines), !rawHex.isEmpty
    {
      guard let data = Self.decodeHex32(rawHex) else {
        throw Abort(.badRequest, reason: "--subject-hmac must be 64 hex characters (32 bytes).")
      }
      return (data, nil)
    }
    guard let rawUserId, let uuid = UUID(uuidString: rawUserId) else {
      throw Abort(.badRequest, reason: "Specify --user-id <uuid> or --subject-hmac <64-hex>.")
    }
    guard let hmac = try await store.findSubjectHMAC(forUserId: uuid) else {
      throw Abort(.notFound, reason: "No subject HMAC found for user \(uuid).")
    }
    return (hmac, uuid)
  }

  static func decodeHex32(_ hex: String) -> Data? {
    let chars = Array(hex.utf8)
    guard chars.count == 64 else { return nil }
    var data = Data(capacity: 32)
    var index = 0
    while index < 64 {
      guard let hi = hexNibble(chars[index]), let lo = hexNibble(chars[index + 1]) else {
        return nil
      }
      data.append((hi << 4) | lo)
      index += 2
    }
    return data
  }

  private static func hexNibble(_ byte: UInt8) -> UInt8? {
    switch byte {
    case UInt8(ascii: "0")...UInt8(ascii: "9"): return byte - UInt8(ascii: "0")
    case UInt8(ascii: "a")...UInt8(ascii: "f"): return byte - UInt8(ascii: "a") + 10
    case UInt8(ascii: "A")...UInt8(ascii: "F"): return byte - UInt8(ascii: "A") + 10
    default: return nil
    }
  }
}
