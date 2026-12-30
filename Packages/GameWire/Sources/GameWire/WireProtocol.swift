import Foundation

public enum GameWire {
  public static let protocolVersion: Int = 3
  public static let currentConsentVersion: Int = 3
}

public enum WireCloseCode: UInt16, Codable, Hashable, Sendable {
  case roomMoved = 4001
  case serverDraining = 4002
  case sessionReplaced = 4003
  case unauthorized = 4004
  case protocolError = 4005
}

public protocol WireMessage: Sendable {
  var type: String { get }
  func encodePayload(to encoder: any Encoder) throws
  init(type: String, payload: any Decoder) throws
}

public struct WireEnvelope<Message: WireMessage>: Codable, Sendable {
  public let protocolVersion: Int
  public let matchId: UUID?
  public let seq: Int
  public let message: Message

  public init(
    protocolVersion: Int = GameWire.protocolVersion,
    matchId: UUID? = nil,
    seq: Int,
    message: Message
  ) {
    self.protocolVersion = protocolVersion
    self.matchId = matchId
    self.seq = seq
    self.message = message
  }

  private enum CodingKeys: String, CodingKey {
    case protocolVersion
    case matchId
    case seq
    case type
    case payload
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self.protocolVersion = try container.decode(Int.self, forKey: .protocolVersion)
    self.matchId = try container.decodeIfPresent(UUID.self, forKey: .matchId)
    self.seq = try container.decode(Int.self, forKey: .seq)
    let type = try container.decode(String.self, forKey: .type)
    let isPayloadMissingOrNil =
      if !container.contains(.payload) {
        true
      } else {
        try container.decodeNil(forKey: .payload)
      }
    if isPayloadMissingOrNil {
      let emptyDecoder = EmptyObjectDecoder(
        codingPath: container.codingPath + [CodingKeys.payload]
      )
      self.message = try Message(type: type, payload: emptyDecoder)
    } else {
      let payloadDecoder = try container.superDecoder(forKey: .payload)
      self.message = try Message(type: type, payload: payloadDecoder)
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(protocolVersion, forKey: .protocolVersion)
    try container.encode(matchId, forKey: .matchId)
    try container.encode(seq, forKey: .seq)
    try container.encode(message.type, forKey: .type)
    let payloadEncoder = container.superEncoder(forKey: .payload)
    try message.encodePayload(to: payloadEncoder)
  }
}

extension WireEnvelope: Equatable where Message: Equatable {}
extension WireEnvelope: Hashable where Message: Hashable {}

// MARK: - Internal Empty Payload Support

internal struct EmptyPayload: Codable {}

internal enum EmptyCodingKeys: CodingKey {}

private struct EmptyObjectDecoder: Decoder {
  let codingPath: [any CodingKey]
  var userInfo: [CodingUserInfoKey: Any] { [:] }

  func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
    KeyedDecodingContainer(EmptyKeyedDecodingContainer<Key>(codingPath: codingPath))
  }

  func unkeyedContainer() throws -> any UnkeyedDecodingContainer {
    throw DecodingError.typeMismatch(
      [String].self,
      .init(codingPath: codingPath, debugDescription: "Expected empty object payload")
    )
  }

  func singleValueContainer() throws -> any SingleValueDecodingContainer {
    throw DecodingError.typeMismatch(
      String.self,
      .init(codingPath: codingPath, debugDescription: "Expected empty object payload")
    )
  }
}

private struct EmptyKeyedDecodingContainer<Key: CodingKey>: KeyedDecodingContainerProtocol {
  let codingPath: [any CodingKey]
  var allKeys: [Key] { [] }

  func contains(_ key: Key) -> Bool { false }

  func decodeNil(forKey key: Key) throws -> Bool { true }

  func decode(_ type: Bool.Type, forKey key: Key) throws -> Bool { throw missing(key) }
  func decode(_ type: String.Type, forKey key: Key) throws -> String { throw missing(key) }
  func decode(_ type: Double.Type, forKey key: Key) throws -> Double { throw missing(key) }
  func decode(_ type: Float.Type, forKey key: Key) throws -> Float { throw missing(key) }
  func decode(_ type: Int.Type, forKey key: Key) throws -> Int { throw missing(key) }
  func decode(_ type: Int8.Type, forKey key: Key) throws -> Int8 { throw missing(key) }
  func decode(_ type: Int16.Type, forKey key: Key) throws -> Int16 { throw missing(key) }
  func decode(_ type: Int32.Type, forKey key: Key) throws -> Int32 { throw missing(key) }
  func decode(_ type: Int64.Type, forKey key: Key) throws -> Int64 { throw missing(key) }
  func decode(_ type: UInt.Type, forKey key: Key) throws -> UInt { throw missing(key) }
  func decode(_ type: UInt8.Type, forKey key: Key) throws -> UInt8 { throw missing(key) }
  func decode(_ type: UInt16.Type, forKey key: Key) throws -> UInt16 { throw missing(key) }
  func decode(_ type: UInt32.Type, forKey key: Key) throws -> UInt32 { throw missing(key) }
  func decode(_ type: UInt64.Type, forKey key: Key) throws -> UInt64 { throw missing(key) }
  func decode<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T { throw missing(key) }

  func nestedContainer<NestedKey: CodingKey>(
    keyedBy type: NestedKey.Type,
    forKey key: Key
  ) throws -> KeyedDecodingContainer<NestedKey> {
    throw missing(key)
  }

  func nestedUnkeyedContainer(forKey key: Key) throws -> any UnkeyedDecodingContainer {
    throw missing(key)
  }

  func superDecoder() throws -> any Decoder {
    EmptyObjectDecoder(codingPath: codingPath)
  }

  func superDecoder(forKey key: Key) throws -> any Decoder {
    EmptyObjectDecoder(codingPath: codingPath + [key])
  }

  private func missing(_ key: Key) -> DecodingError {
    DecodingError.keyNotFound(
      key,
      .init(
        codingPath: codingPath,
        debugDescription: "Missing key '\(key.stringValue)' in empty payload")
    )
  }
}
