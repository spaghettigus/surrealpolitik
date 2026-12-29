import Foundation

/// Who a session belongs to, and nothing else: anything decoded here could keep a player from
/// signing in.
public struct AuthenticatedUser: Sendable, Hashable {
  public let userId: UUID
  public let sessionTokenHash: Data?

  public init(userId: UUID, sessionTokenHash: Data? = nil) {
    self.userId = userId
    self.sessionTokenHash = sessionTokenHash
  }
}
