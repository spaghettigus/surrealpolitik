import Foundation
import GameCore

public struct AuthenticatedUser: Sendable, Hashable {
  public let userId: UUID
  public let username: String?
  public let currentSeasonElo: Int
  public let look: CandidateLook?

  public init(userId: UUID, username: String?, currentSeasonElo: Int, look: CandidateLook?) {
    self.userId = userId
    self.username = username
    self.currentSeasonElo = currentSeasonElo
    self.look = look
  }
}
