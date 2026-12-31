import Foundation

public enum ClientMessage: WireMessage, Hashable {
  case joinQueue(JoinQueue)
  case leaveQueue
  case submitMove(SubmitMove)
  case quitMatch
  case requestSnapshot
  case acceptComputerMatch(AcceptComputerMatch)
  case offerRematch
  case acceptRematch
  case declineRematch
  case unknown(type: String)

  public var type: String {
    switch self {
    case .joinQueue: "joinQueue"
    case .leaveQueue: "leaveQueue"
    case .submitMove: "submitMove"
    case .quitMatch: "quitMatch"
    case .requestSnapshot: "requestSnapshot"
    case .acceptComputerMatch: "acceptComputerMatch"
    case .offerRematch: "offerRematch"
    case .acceptRematch: "acceptRematch"
    case .declineRematch: "declineRematch"
    case .unknown(let type): type
    }
  }

  public func encodePayload(to encoder: any Encoder) throws {
    switch self {
    case .joinQueue(let payload):
      try payload.encode(to: encoder)
    case .submitMove(let payload):
      try payload.encode(to: encoder)
    case .acceptComputerMatch(let payload):
      try payload.encode(to: encoder)
    case .leaveQueue, .quitMatch, .requestSnapshot, .offerRematch, .acceptRematch, .declineRematch,
      .unknown:
      try EmptyPayload().encode(to: encoder)
    }
  }

  public init(type: String, payload: any Decoder) throws {
    switch type {
    case "joinQueue":
      self = .joinQueue(try JoinQueue(from: payload))
    case "leaveQueue":
      _ = try payload.container(keyedBy: EmptyCodingKeys.self)
      self = .leaveQueue
    case "submitMove":
      self = .submitMove(try SubmitMove(from: payload))
    case "quitMatch":
      _ = try payload.container(keyedBy: EmptyCodingKeys.self)
      self = .quitMatch
    case "requestSnapshot":
      _ = try payload.container(keyedBy: EmptyCodingKeys.self)
      self = .requestSnapshot
    case "acceptComputerMatch":
      self = .acceptComputerMatch(try AcceptComputerMatch(from: payload))
    case "offerRematch":
      _ = try payload.container(keyedBy: EmptyCodingKeys.self)
      self = .offerRematch
    case "acceptRematch":
      _ = try payload.container(keyedBy: EmptyCodingKeys.self)
      self = .acceptRematch
    case "declineRematch":
      _ = try payload.container(keyedBy: EmptyCodingKeys.self)
      self = .declineRematch
    default:
      self = .unknown(type: type)
    }
  }
}
