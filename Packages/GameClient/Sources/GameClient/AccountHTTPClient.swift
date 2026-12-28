import Foundation
internal import GameWire

/// HTTP client for authentication, account profile, username, consent, and account deletion.
///
/// Decodes via `WireJSON`, attaches `Authorization: Bearer <token>`, wipes stored tokens
/// on `401`, and maps every wire error into `ClientHTTPError`.
public struct AccountHTTPClient: Sendable {
  public let baseURL: URL
  private let transport: any HTTPTransport
  private let tokenStore: any TokenStoring

  public init(
    baseURL: URL,
    transport: any HTTPTransport = URLSessionHTTPTransport(),
    tokenStore: any TokenStoring
  ) {
    self.baseURL = baseURL
    self.transport = transport
    self.tokenStore = tokenStore
  }

  public func requestChallenge() async throws(ClientHTTPError) -> ClientAuthChallenge {
    let response = try await perform(
      method: "POST",
      path: "/v1/auth/apple/challenge",
      requiresAuth: false
    )
    let wire: AuthChallengeResponse = try decode(response.body)
    return ClientAuthChallenge(wire: wire)
  }

  public func signInWithApple(
    nonce: String,
    identityToken: String,
    authorizationCode: String
  ) async throws(ClientHTTPError) -> ClientAuthSession {
    let payload = AppleSignInRequest(
      nonce: nonce,
      identityToken: identityToken,
      authorizationCode: authorizationCode
    )
    let body = try encode(payload)
    let response = try await perform(
      method: "POST",
      path: "/v1/auth/apple",
      body: body,
      requiresAuth: false
    )
    let wire: AuthSessionResponse = try decode(response.body)
    let session = ClientAuthSession(wire: wire)
    await tokenStore.saveToken(session.sessionToken)
    return session
  }

  public func signOut() async throws(ClientHTTPError) {
    _ = try await perform(
      method: "POST",
      path: "/v1/auth/signout",
      requiresAuth: true
    )
    await tokenStore.clearToken()
  }

  public func fetchAccount() async throws(ClientHTTPError) -> ClientAccount {
    let response = try await perform(
      method: "GET",
      path: "/v1/account",
      requiresAuth: true
    )
    let wire: AccountProfile = try decode(response.body)
    return ClientAccount(wire: wire)
  }

  public func updateUsername(_ username: String) async throws(ClientHTTPError) -> ClientAccount {
    let body = try encode(UpdateUsernameRequest(username: username))
    let response = try await perform(
      method: "PUT",
      path: "/v1/account/username",
      body: body,
      requiresAuth: true
    )
    let wire: AccountProfile = try decode(response.body)
    return ClientAccount(wire: wire)
  }

  public func acceptConsent(version: Int = 1) async throws(ClientHTTPError) -> ClientAccount {
    let body = try encode(UpdateConsentRequest(version: version))
    let response = try await perform(
      method: "PUT",
      path: "/v1/account/consent",
      body: body,
      requiresAuth: true
    )
    let wire: AccountProfile = try decode(response.body)
    return ClientAccount(wire: wire)
  }

  public func withdrawConsent() async throws(ClientHTTPError) -> ClientAccount {
    let response = try await perform(
      method: "DELETE",
      path: "/v1/account/consent",
      requiresAuth: true
    )
    let wire: AccountProfile = try decode(response.body)
    return ClientAccount(wire: wire)
  }

  public func deleteAccount() async throws(ClientHTTPError) {
    _ = try await perform(
      method: "DELETE",
      path: "/v1/account",
      requiresAuth: true
    )
    await tokenStore.clearToken()
  }

  // MARK: - Internal Helpers

  internal func perform(
    method: String,
    path: String,
    body: Data? = nil,
    requiresAuth: Bool
  ) async throws(ClientHTTPError) -> HTTPResponse {
    var request = URLRequest(url: endpointURL(path: path))
    request.httpMethod = method
    request.setValue("application/json", forHTTPHeaderField: "Accept")

    if let body {
      request.httpBody = body
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    }

    if requiresAuth {
      guard let token = await tokenStore.loadToken(), !token.isEmpty else {
        throw .missingSessionToken
      }
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }

    let response: HTTPResponse
    do {
      response = try await transport.send(request)
    } catch let error as ClientHTTPError {
      throw error
    } catch {
      throw .transportFailed(error.localizedDescription)
    }

    if response.statusCode == 401 {
      await tokenStore.clearToken()
    }

    guard (200...299).contains(response.statusCode) else {
      if let wireError = try? WireJSON.makeDecoder().decode(
        HTTPErrorResponse.self,
        from: response.body
      ) {
        throw .server(
          statusCode: response.statusCode,
          code: ClientHTTPErrorCode(wire: wireError.code),
          retryAfter: wireError.retryAfter,
          message: wireError.message
        )
      }
      let message = String(data: response.body, encoding: .utf8)
      throw .unexpectedStatus(statusCode: response.statusCode, message: message)
    }

    return response
  }

  internal func encode<T: Encodable>(_ value: T) throws(ClientHTTPError) -> Data {
    do {
      return try WireJSON.makeEncoder().encode(value)
    } catch {
      throw .decodingFailed(error.localizedDescription)
    }
  }

  internal func decode<T: Decodable>(_ data: Data) throws(ClientHTTPError) -> T {
    do {
      return try WireJSON.makeDecoder().decode(T.self, from: data)
    } catch {
      throw .decodingFailed(error.localizedDescription)
    }
  }

  private func endpointURL(path: String) -> URL {
    let trimmedBase = baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    let normalizedPath = path.hasPrefix("/") ? path : "/\(path)"
    return URL(string: trimmedBase + normalizedPath) ?? baseURL.appendingPathComponent(path)
  }
}
