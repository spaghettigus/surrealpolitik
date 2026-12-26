public enum MatchEvent: Codable, Hashable, Sendable {
  case submitMove(seat: PlayerSeat, ideology: Ideology)
  case turnTimedOut
}

public enum MatchError: Error, Equatable, Hashable, Sendable {
  case matchFinished
  case alreadySubmitted(PlayerSeat)
}
