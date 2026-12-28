import Foundation

/// Who a session belongs to, and nothing else: anything decoded here could keep a player from
/// signing in.
public struct AuthenticatedUser: Sendable, Hashable {
  public let userId: UUID

  public init(userId: UUID) {
    self.userId = userId
  }
}
