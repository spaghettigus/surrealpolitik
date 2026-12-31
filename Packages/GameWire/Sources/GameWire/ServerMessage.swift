import Foundation

public enum ServerMessage: WireMessage, Hashable {
  case hello(Hello)
  case queueStatus(QueueStatus)
  case queueLeft(QueueLeft)
  case matchFound(MatchFound)
  case matchSnapshot(MatchSnapshot)
  case moveAccepted(MoveAck)
  case moveRejected(MoveRejection)
  case opponentLocked(TurnRef)
  case opponentPresence(Presence)
  case turnResolved(TurnResolved)
  case matchFinished(MatchFinished)
  case rematchOffer(RematchOffer)
  case rematchUnavailable(RematchUnavailable)
  case error(WireError)
  case unknown(type: String)

  public var type: String {
    switch self {
    case .hello: "hello"
    case .queueStatus: "queueStatus"
    case .queueLeft: "queueLeft"
    case .matchFound: "matchFound"
    case .matchSnapshot: "matchSnapshot"
    case .moveAccepted: "moveAccepted"
    case .moveRejected: "moveRejected"
    case .opponentLocked: "opponentLocked"
    case .opponentPresence: "opponentPresence"
    case .turnResolved: "turnResolved"
    case .matchFinished: "matchFinished"
    case .rematchOffer: "rematchOffer"
    case .rematchUnavailable: "rematchUnavailable"
    case .error: "error"
    case .unknown(let type): type
    }
  }

  public func encodePayload(to encoder: any Encoder) throws {
    switch self {
    case .hello(let payload):
      try payload.encode(to: encoder)
    case .queueStatus(let payload):
      try payload.encode(to: encoder)
    case .queueLeft(let payload):
      try payload.encode(to: encoder)
    case .matchFound(let payload):
      try payload.encode(to: encoder)
    case .matchSnapshot(let payload):
      try payload.encode(to: encoder)
    case .moveAccepted(let payload):
      try payload.encode(to: encoder)
    case .moveRejected(let payload):
      try payload.encode(to: encoder)
    case .opponentLocked(let payload):
      try payload.encode(to: encoder)
    case .opponentPresence(let payload):
      try payload.encode(to: encoder)
    case .turnResolved(let payload):
      try payload.encode(to: encoder)
    case .matchFinished(let payload):
      try payload.encode(to: encoder)
    case .rematchOffer(let payload):
      try payload.encode(to: encoder)
    case .rematchUnavailable(let payload):
      try payload.encode(to: encoder)
    case .error(let payload):
      try payload.encode(to: encoder)
    case .unknown:
      try EmptyPayload().encode(to: encoder)
    }
  }

  public init(type: String, payload: any Decoder) throws {
    switch type {
    case "hello":
      self = .hello(try Hello(from: payload))
    case "queueStatus":
      self = .queueStatus(try QueueStatus(from: payload))
    case "queueLeft":
      self = .queueLeft(try QueueLeft(from: payload))
    case "matchFound":
      self = .matchFound(try MatchFound(from: payload))
    case "matchSnapshot":
      self = .matchSnapshot(try MatchSnapshot(from: payload))
    case "moveAccepted":
      self = .moveAccepted(try MoveAck(from: payload))
    case "moveRejected":
      self = .moveRejected(try MoveRejection(from: payload))
    case "opponentLocked":
      self = .opponentLocked(try TurnRef(from: payload))
    case "opponentPresence":
      self = .opponentPresence(try Presence(from: payload))
    case "turnResolved":
      self = .turnResolved(try TurnResolved(from: payload))
    case "matchFinished":
      self = .matchFinished(try MatchFinished(from: payload))
    case "rematchOffer":
      self = .rematchOffer(try RematchOffer(from: payload))
    case "rematchUnavailable":
      self = .rematchUnavailable(try RematchUnavailable(from: payload))
    case "error":
      self = .error(try WireError(from: payload))
    default:
      self = .unknown(type: type)
    }
  }
}
