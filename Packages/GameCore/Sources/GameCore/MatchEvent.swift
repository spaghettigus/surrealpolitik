public enum MatchEvent: Codable, Hashable, Sendable {
  case submitMove(seat: PlayerSeat, turnIndex: Int, ideology: Ideology)
  case turnTimedOut(turnIndex: Int)
  case forfeit(seat: PlayerSeat, turnIndex: Int)
  case playerReturned(seat: PlayerSeat, turnIndex: Int)
}

public enum MatchError: Error, Equatable, Hashable, Sendable {
  case matchFinished
  case alreadySubmitted(PlayerSeat)
  case staleTurn(expected: Int, actual: Int)
  case ideologyOutOfRange(ideology: Ideology, anchor: Ideology, allowed: [Ideology])
}
