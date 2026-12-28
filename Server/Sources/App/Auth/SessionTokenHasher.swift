import Vapor

public enum SessionTokenHasher {
  /// The 32-byte SHA-256 digest stored in `user_sessions.token_hash`. Raw tokens are never stored.
  public static func hash(_ token: String) -> Data {
    Data(SHA256.hash(data: Data(token.utf8)))
  }
}
