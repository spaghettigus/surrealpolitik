import Crypto
import Foundation
import GameCore
import GameWire
import JWT
import Logging
import SwiftASN1
import Testing
import Vapor
import VaporTesting
import X509

@testable import App

private struct StubAppStoreVerifier: AppStoreJWSVerifying {
  let transactions: [String: VerifiedAppStoreTransaction]
  let notifications: [String: VerifiedAppStoreNotification]

  func verifyTransaction(signedTransactionInfo: String) async throws -> VerifiedAppStoreTransaction
  {
    guard let txn = transactions[signedTransactionInfo] else {
      throw AppStoreVerificationError.invalidSignature("unknown stub transaction")
    }
    return txn
  }

  func verifyNotification(signedPayload: String) async throws -> VerifiedAppStoreNotification {
    guard let note = notifications[signedPayload] else {
      throw AppStoreVerificationError.invalidSignature("unknown stub notification")
    }
    return note
  }
}

/// Builds a real 3-certificate ECDSA P-256 Apple-style certificate chain (`leaf -> intermediate -> root`)
/// with optional Apple App Store leaf OID (`1.2.840.113635.100.6.11.1`) and WWDR intermediate OID
/// (`1.2.840.113635.100.6.2.1`) so `X5CAppStoreJWSVerifier` + `AppleAppStoreOIDPolicy` are tested
/// cryptographically end-to-end.
private enum TestX5CJWSBuilder {
  struct Chain {
    let rootPEM: String
    let x5cBase64DER: [String]
    let leafKey: P256.Signing.PrivateKey
  }

  static func makeThreeCertChain(
    includeLeafOID: Bool = true,
    includeIntermediateOID: Bool = true
  ) throws -> Chain {
    let now = Date()
    let notBefore = now.addingTimeInterval(-3_600)
    let notAfter = now.addingTimeInterval(86_400)

    let rootKey = P256.Signing.PrivateKey()
    let rootName = try DistinguishedName { CommonName("Surrealpolitik Test Apple Root CA G3") }
    let rootCert = try Certificate(
      version: .v3,
      serialNumber: .init(),
      publicKey: .init(rootKey.publicKey),
      notValidBefore: notBefore,
      notValidAfter: notAfter,
      issuer: rootName,
      subject: rootName,
      signatureAlgorithm: .ecdsaWithSHA256,
      extensions: Certificate.Extensions {
        Critical(BasicConstraints.isCertificateAuthority(maxPathLength: nil))
        Critical(KeyUsage(keyCertSign: true, cRLSign: true))
      },
      issuerPrivateKey: .init(rootKey)
    )

    let intermediateKey = P256.Signing.PrivateKey()
    let intermediateName = try DistinguishedName {
      CommonName("Surrealpolitik Test Apple WWDR Intermediate")
    }
    var intermediateExtensions = try Certificate.Extensions {
      Critical(BasicConstraints.isCertificateAuthority(maxPathLength: 0))
      Critical(KeyUsage(keyCertSign: true, cRLSign: true))
    }
    if includeIntermediateOID {
      try intermediateExtensions.append(
        Certificate.Extension(
          oid: AppleAppStoreOIDPolicy.intermediateOID,
          critical: false,
          value: [0x05, 0x00]
        ))
    }
    let intermediateCert = try Certificate(
      version: .v3,
      serialNumber: .init(),
      publicKey: .init(intermediateKey.publicKey),
      notValidBefore: notBefore,
      notValidAfter: notAfter,
      issuer: rootName,
      subject: intermediateName,
      signatureAlgorithm: .ecdsaWithSHA256,
      extensions: intermediateExtensions,
      issuerPrivateKey: .init(rootKey)
    )

    let leafKey = P256.Signing.PrivateKey()
    let leafName = try DistinguishedName { CommonName("Surrealpolitik Test App Store Signer") }
    var leafExtensions = try Certificate.Extensions {
      Critical(BasicConstraints.notCertificateAuthority)
      Critical(KeyUsage(digitalSignature: true))
    }
    if includeLeafOID {
      try leafExtensions.append(
        Certificate.Extension(
          oid: AppleAppStoreOIDPolicy.leafOID,
          critical: false,
          value: [0x05, 0x00]
        ))
    }
    let leafCert = try Certificate(
      version: .v3,
      serialNumber: .init(),
      publicKey: .init(leafKey.publicKey),
      notValidBefore: notBefore,
      notValidAfter: notAfter,
      issuer: intermediateName,
      subject: leafName,
      signatureAlgorithm: .ecdsaWithSHA256,
      extensions: leafExtensions,
      issuerPrivateKey: .init(intermediateKey)
    )

    func derB64(_ cert: Certificate) throws -> String {
      var s = DER.Serializer()
      try cert.serialize(into: &s)
      return Data(s.serializedBytes).base64EncodedString()
    }

    return Chain(
      rootPEM: try rootCert.serializeAsPEM().pemString,
      x5cBase64DER: [try derB64(leafCert), try derB64(intermediateCert), try derB64(rootCert)],
      leafKey: leafKey
    )
  }

  static func makeTwoCertChain() throws -> Chain {
    let now = Date()
    let notBefore = now.addingTimeInterval(-3_600)
    let notAfter = now.addingTimeInterval(86_400)

    let rootKey = P256.Signing.PrivateKey()
    let rootName = try DistinguishedName { CommonName("Short Root CA") }
    let rootCert = try Certificate(
      version: .v3,
      serialNumber: .init(),
      publicKey: .init(rootKey.publicKey),
      notValidBefore: notBefore,
      notValidAfter: notAfter,
      issuer: rootName,
      subject: rootName,
      signatureAlgorithm: .ecdsaWithSHA256,
      extensions: Certificate.Extensions {
        Critical(BasicConstraints.isCertificateAuthority(maxPathLength: nil))
        Critical(KeyUsage(keyCertSign: true, cRLSign: true))
      },
      issuerPrivateKey: .init(rootKey)
    )

    let leafKey = P256.Signing.PrivateKey()
    let leafName = try DistinguishedName { CommonName("Direct Leaf") }
    var leafExtensions = try Certificate.Extensions {
      Critical(BasicConstraints.notCertificateAuthority)
      Critical(KeyUsage(digitalSignature: true))
    }
    try leafExtensions.append(
      Certificate.Extension(
        oid: AppleAppStoreOIDPolicy.leafOID,
        critical: false,
        value: [0x05, 0x00]
      ))
    let leafCert = try Certificate(
      version: .v3,
      serialNumber: .init(),
      publicKey: .init(leafKey.publicKey),
      notValidBefore: notBefore,
      notValidAfter: notAfter,
      issuer: rootName,
      subject: leafName,
      signatureAlgorithm: .ecdsaWithSHA256,
      extensions: leafExtensions,
      issuerPrivateKey: .init(rootKey)
    )

    func derB64(_ cert: Certificate) throws -> String {
      var s = DER.Serializer()
      try cert.serialize(into: &s)
      return Data(s.serializedBytes).base64EncodedString()
    }

    return Chain(
      rootPEM: try rootCert.serializeAsPEM().pemString,
      x5cBase64DER: [try derB64(leafCert), try derB64(rootCert)],
      leafKey: leafKey
    )
  }

  struct JWSHeader: Encodable {
    let alg: String
    let x5c: [String]
  }

  static func sign<Payload: Encodable>(
    payload: Payload,
    chain: Chain,
    alg: String = "ES256"
  ) throws -> String {
    let headerData = try JSONEncoder().encode(JWSHeader(alg: alg, x5c: chain.x5cBase64DER))
    let payloadData = try JSONEncoder().encode(payload)
    let signingInput = "\(base64URL(headerData)).\(base64URL(payloadData))"
    let signature = try chain.leafKey.signature(for: Data(signingInput.utf8))
    return "\(signingInput).\(base64URL(signature.rawRepresentation))"
  }

  static func base64URL(_ data: Data) -> String {
    data.base64EncodedString()
      .replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
  }
}

@Suite("StoreKit 2 X5C JWS Cryptographic Verification")
struct AppStoreJWSVerifierTests {
  @Test(
    "X5CAppStoreJWSVerifier verifies valid 3-cert Apple OID ES256 JWS and rejects valid-JSON tamper, missing OIDs, wrong chain length, non-ES256 alg, untrusted root, wrong bundle, and disallowed environments"
  )
  func cryptographicX5CVerification() async throws {
    let trustedChain = try TestX5CJWSBuilder.makeThreeCertChain()
    let untrustedChain = try TestX5CJWSBuilder.makeThreeCertChain()
    let missingLeafOIDChain = try TestX5CJWSBuilder.makeThreeCertChain(includeLeafOID: false)
    let missingIntermediateOIDChain = try TestX5CJWSBuilder.makeThreeCertChain(
      includeIntermediateOID: false)
    let twoCertChain = try TestX5CJWSBuilder.makeTwoCertChain()

    let verifier = try X5CAppStoreJWSVerifier(
      rootCertificatePEMs: [trustedChain.rootPEM],
      expectedBundleId: "com.surrealdente.surrealpolitik",
      allowXcodeEnvironment: false,
      allowSandboxEnvironment: false
    )

    let nowMs = Int64(Date().timeIntervalSince1970 * 1_000)
    let tokenId = UUID()
    let validPayload = AppleJWSTransactionPayload(
      originalTransactionId: "orig-1001",
      transactionId: "txn-1001",
      bundleId: "com.surrealdente.surrealpolitik",
      productId: PassCatalog.season1.passProductId,
      environment: "Production",
      appAccountToken: tokenId.uuidString,
      purchaseDate: nowMs,
      revocationDate: nil,
      signedDateMs: nowMs
    )
    let validJWS = try TestX5CJWSBuilder.sign(payload: validPayload, chain: trustedChain)
    let verified = try await verifier.verifyTransaction(signedTransactionInfo: validJWS)
    #expect(verified.originalTransactionId == "orig-1001")
    #expect(verified.productId == PassCatalog.season1.passProductId)
    #expect(verified.appAccountToken == tokenId)
    #expect(verified.environment == .production)

    // Real cryptographic tamper test: valid JSON payload with modified field + original ES256 signature -> rejected!
    let forgedPayload = AppleJWSTransactionPayload(
      originalTransactionId: "orig-forged",
      transactionId: "txn-1001",
      bundleId: "com.surrealdente.surrealpolitik",
      productId: PassCatalog.season1.passProductId,
      environment: "Production",
      appAccountToken: tokenId.uuidString,
      purchaseDate: nowMs,
      revocationDate: nil,
      signedDateMs: nowMs
    )
    let segments = validJWS.split(separator: ".").map(String.init)
    let forgedPayloadB64 = TestX5CJWSBuilder.base64URL(try JSONEncoder().encode(forgedPayload))
    let tamperedValidJSONJWS = "\(segments[0]).\(forgedPayloadB64).\(segments[2])"
    await #expect(throws: AppStoreVerificationError.self) {
      _ = try await verifier.verifyTransaction(signedTransactionInfo: tamperedValidJSONJWS)
    }

    // Missing Apple App Store leaf OID (even chaining to trusted root!) -> rejected
    let missingLeafVerifier = try X5CAppStoreJWSVerifier(
      rootCertificatePEMs: [missingLeafOIDChain.rootPEM],
      expectedBundleId: "com.surrealdente.surrealpolitik"
    )
    let missingLeafJWS = try TestX5CJWSBuilder.sign(
      payload: validPayload, chain: missingLeafOIDChain)
    await #expect(throws: AppStoreVerificationError.self) {
      _ = try await missingLeafVerifier.verifyTransaction(signedTransactionInfo: missingLeafJWS)
    }

    // Missing Apple WWDR intermediate OID -> rejected
    let missingInterVerifier = try X5CAppStoreJWSVerifier(
      rootCertificatePEMs: [missingIntermediateOIDChain.rootPEM],
      expectedBundleId: "com.surrealdente.surrealpolitik"
    )
    let missingInterJWS = try TestX5CJWSBuilder.sign(
      payload: validPayload, chain: missingIntermediateOIDChain)
    await #expect(throws: AppStoreVerificationError.self) {
      _ = try await missingInterVerifier.verifyTransaction(signedTransactionInfo: missingInterJWS)
    }

    // 2-certificate chain (not Apple's 3-cert chain) -> rejected
    let twoCertVerifier = try X5CAppStoreJWSVerifier(
      rootCertificatePEMs: [twoCertChain.rootPEM],
      expectedBundleId: "com.surrealdente.surrealpolitik"
    )
    let twoCertJWS = try TestX5CJWSBuilder.sign(payload: validPayload, chain: twoCertChain)
    await #expect(throws: AppStoreVerificationError.self) {
      _ = try await twoCertVerifier.verifyTransaction(signedTransactionInfo: twoCertJWS)
    }

    // Non-ES256 algorithm header (RS256 / ES384 / none) -> rejected before signature check
    for badAlg in ["RS256", "ES384", "none"] {
      let badAlgJWS = try TestX5CJWSBuilder.sign(
        payload: validPayload, chain: trustedChain, alg: badAlg)
      await #expect(throws: AppStoreVerificationError.self) {
        _ = try await verifier.verifyTransaction(signedTransactionInfo: badAlgJWS)
      }
    }

    // Untrusted root CA -> rejected
    let untrustedJWS = try TestX5CJWSBuilder.sign(payload: validPayload, chain: untrustedChain)
    await #expect(throws: AppStoreVerificationError.self) {
      _ = try await verifier.verifyTransaction(signedTransactionInfo: untrustedJWS)
    }

    // Wrong bundleId -> rejected
    let wrongBundle = AppleJWSTransactionPayload(
      originalTransactionId: "orig-1002",
      transactionId: "txn-1002",
      bundleId: "com.evil.clone",
      productId: PassCatalog.season1.passProductId,
      environment: "Production",
      appAccountToken: nil,
      purchaseDate: nowMs,
      revocationDate: nil,
      signedDateMs: nowMs
    )
    let wrongBundleJWS = try TestX5CJWSBuilder.sign(payload: wrongBundle, chain: trustedChain)
    await #expect(throws: AppStoreVerificationError.invalidBundleId("com.evil.clone")) {
      _ = try await verifier.verifyTransaction(signedTransactionInfo: wrongBundleJWS)
    }

    // Xcode & Sandbox rejected when disallowed
    for disallowedEnv in ["Xcode", "Sandbox"] {
      let envPayload = AppleJWSTransactionPayload(
        originalTransactionId: "orig-\(disallowedEnv)",
        transactionId: "txn-\(disallowedEnv)",
        bundleId: "com.surrealdente.surrealpolitik",
        productId: PassCatalog.season1.passProductId,
        environment: disallowedEnv,
        appAccountToken: nil,
        purchaseDate: nowMs,
        revocationDate: nil,
        signedDateMs: nowMs
      )
      let envJWS = try TestX5CJWSBuilder.sign(payload: envPayload, chain: trustedChain)
      await #expect(throws: AppStoreVerificationError.disallowedEnvironment(disallowedEnv)) {
        _ = try await verifier.verifyTransaction(signedTransactionInfo: envJWS)
      }
    }
  }
}

@Suite("Mid-Queue Refund Matchmaking Ownership Recheck")
struct MatchmakerMidQueueRefundTests {
  @Test("Mid-queue Pass refund evicts refunded player during pairing and preserves innocent rival")
  func midQueueRefundEvictsAndPreservesRival() async throws {
    let store = InMemoryMatchStore()
    let clock = TestClock()
    let logger = Logger(label: "test.matchmaker.refund")

    let alice = UUID()
    let bob = UUID()
    await store.addUser(alice, rating: 1_200, username: "Alice")
    await store.addUser(bob, rating: 1_200, username: "Bob")

    let now = Date()
    let passTxn = VerifiedAppStoreTransaction(
      originalTransactionId: "orig-queue-pass",
      transactionId: "txn-queue-1",
      bundleId: "com.surrealdente.surrealpolitik",
      productId: PassCatalog.season1.passProductId,
      environment: .production,
      appAccountToken: alice,
      purchaseDate: now,
      signedDate: now
    )
    _ = try await store.recordVerifiedPurchase(
      userId: alice, transaction: passTxn, seasonId: PassCatalog.season1Id, kind: .pass)

    let config = ConnectionConfig()
    let registry = RoomRegistry(
      store: store, clock: clock, config: config, instanceId: UUID(), logger: logger)
    let matchmaker = MatchmakerActor(
      store: store, registry: registry, clock: clock, logger: logger,
      drawSchedule: { Fixtures.schedule },
      pickStageHost: { .playerOne }
    )

    let chAlice = FakeOutboundChannel()
    let chBob = FakeOutboundChannel()

    // Alice joins queue wearing Instant Package item `gilded_fez` (valid while Pass is owned!)
    var passLook = CandidateLook.boarMagnate
    passLook.hat = "gilded_fez"
    await matchmaker.joinQueue(
      userId: alice,
      channel: chAlice,
      join: JoinQueue(
        bases: Fixtures.profile(.liberal).bases,
        look: passLook,
        stageLook: .standardBroadsheet
      ),
      clientSeq: 1
    )
    #expect(await matchmaker.waitingUsers == [alice])

    // While Alice is waiting in queue, her Pass is refunded via App Store Notification V2!
    let refundTxn = VerifiedAppStoreTransaction(
      originalTransactionId: "orig-queue-pass",
      transactionId: "txn-queue-2",
      bundleId: "com.surrealdente.surrealpolitik",
      productId: PassCatalog.season1.passProductId,
      environment: .production,
      appAccountToken: alice,
      purchaseDate: now,
      revocationDate: now.addingTimeInterval(30),
      signedDate: now.addingTimeInterval(30)
    )
    _ = try await store.applyPurchaseRevocation(
      transaction: refundTxn,
      seasonId: PassCatalog.season1Id,
      kind: .pass,
      revokedAt: now.addingTimeInterval(30)
    )

    // Bob joins queue -> pairing re-checks ownership, rejects Alice with unownedItem, and keeps Bob queued!
    await matchmaker.joinQueue(
      userId: bob,
      channel: chBob,
      join: JoinQueue(
        bases: Fixtures.profile(.conservative).bases,
        look: .vultureSenator,
        stageLook: .standardBroadsheet
      ),
      clientSeq: 1
    )

    try await eventually {
      await chAlice.sent.contains { sent in
        if case .error(let payload) = sent.message { return payload.code == .unownedItem }
        return false
      }
    }
    #expect(await matchmaker.waitingUsers == [bob])
    #expect(try await store.findActiveMatch(for: alice) == nil)
    #expect(try await store.findActiveMatch(for: bob) == nil)
  }
}

extension PostgresSuite {
  @Suite("StoreKit 2 Purchases, Refunds & Account-Deletion Restore (Postgres 17)")
  struct PostgresPurchaseTests {
    @Test(
      "Full purchase lifecycle: kill switch, pre-verify refund, concurrent claim race, Pass+Completion refund/reversal, appAccountToken binding, webhook 503, and account-deletion restore"
    )
    func purchaseRefundAndRestoreLifecycle() async throws {
      try await withPostgres { app, sql in
        let store = PostgresMatchStore(database: { app.db(.psql) })
        let clock = TestClock()

        let alice = try await insertUser(elo: 1_200, on: sql)
        let bob = try await insertUser(elo: 1_200, on: sql)
        let charlie = try await insertUser(elo: 1_200, on: sql)
        let aliceNew = try await insertUser(elo: 1_200, on: sql)

        // Seed 1,800 earned points (Level 3) for Alice before purchasing Pass or Completion
        try await sql.raw(
          """
          INSERT INTO user_passes (user_id, season_id, owns_pass, owns_completion, earned_points)
          VALUES (\(bind: alice), \(bind: PassCatalog.season1Id), false, false, 1800)
          """
        ).run()

        func insertToken(_ raw: String, for userId: UUID) async throws {
          try await sql.raw(
            """
            INSERT INTO user_sessions (id, user_id, token_hash, created_at, expires_at)
            VALUES (\(bind: UUID()), \(bind: userId), \(bind: SessionTokenHasher.hash(raw)),
                    now(), now() + interval '1 day')
            """
          ).run()
        }
        try await insertToken("tok-alice", for: alice)
        try await insertToken("tok-bob", for: bob)
        try await insertToken("tok-charlie", for: charlie)
        try await insertToken("tok-alice-new", for: aliceNew)

        let t0 = Date(timeIntervalSince1970: 1_767_000_000)
        let t1 = t0.addingTimeInterval(60)
        let t2 = t0.addingTimeInterval(120)
        let t3 = t0.addingTimeInterval(180)

        let passTxn = VerifiedAppStoreTransaction(
          originalTransactionId: "orig-pass-1",
          transactionId: "txn-pass-1",
          bundleId: "com.surrealdente.surrealpolitik",
          productId: PassCatalog.season1.passProductId,
          environment: .production,
          appAccountToken: alice,
          purchaseDate: t0,
          signedDate: t0
        )
        let passRevokedTxn = VerifiedAppStoreTransaction(
          originalTransactionId: "orig-pass-1",
          transactionId: "txn-pass-1-rev",
          bundleId: "com.surrealdente.surrealpolitik",
          productId: PassCatalog.season1.passProductId,
          environment: .production,
          appAccountToken: alice,
          purchaseDate: t0,
          revocationDate: t1,
          signedDate: t1
        )
        let passReversedTxn = VerifiedAppStoreTransaction(
          originalTransactionId: "orig-pass-1",
          transactionId: "txn-pass-1-unrev",
          bundleId: "com.surrealdente.surrealpolitik",
          productId: PassCatalog.season1.passProductId,
          environment: .production,
          appAccountToken: alice,
          purchaseDate: t0,
          revocationDate: nil,
          signedDate: t2
        )
        let completionTxn = VerifiedAppStoreTransaction(
          originalTransactionId: "orig-comp-1",
          transactionId: "txn-comp-1",
          bundleId: "com.surrealdente.surrealpolitik",
          productId: PassCatalog.season1.completionProductId,
          environment: .production,
          appAccountToken: alice,
          purchaseDate: t0,
          signedDate: t0
        )
        let completionRevokedTxn = VerifiedAppStoreTransaction(
          originalTransactionId: "orig-comp-1",
          transactionId: "txn-comp-1-rev",
          bundleId: "com.surrealdente.surrealpolitik",
          productId: PassCatalog.season1.completionProductId,
          environment: .production,
          appAccountToken: alice,
          purchaseDate: t0,
          revocationDate: t3,
          signedDate: t3
        )
        // Unknown transaction refunded BEFORE first verify (M2)
        let preVerifyPreRefundTxn = VerifiedAppStoreTransaction(
          originalTransactionId: "orig-prerefund",
          transactionId: "txn-prerefund-1",
          bundleId: "com.surrealdente.surrealpolitik",
          productId: PassCatalog.season1.passProductId,
          environment: .production,
          appAccountToken: nil,
          purchaseDate: t0,
          signedDate: t0
        )
        let preVerifyRefundedTxn = VerifiedAppStoreTransaction(
          originalTransactionId: "orig-prerefund",
          transactionId: "txn-prerefund-2",
          bundleId: "com.surrealdente.surrealpolitik",
          productId: PassCatalog.season1.passProductId,
          environment: .production,
          appAccountToken: nil,
          purchaseDate: t0,
          revocationDate: t1,
          signedDate: t1
        )
        // Concurrent claim race receipt (M1) — no appAccountToken so both accounts reach the DB race!
        let raceTxn = VerifiedAppStoreTransaction(
          originalTransactionId: "orig-race-1",
          transactionId: "txn-race-1",
          bundleId: "com.surrealdente.surrealpolitik",
          productId: PassCatalog.season1.passProductId,
          environment: .production,
          appAccountToken: nil,
          purchaseDate: t0,
          signedDate: t0
        )

        let verifier = StubAppStoreVerifier(
          transactions: [
            "jws-pass-1": passTxn,
            "jws-pass-1-revoked": passRevokedTxn,
            "jws-pass-1-reversed": passReversedTxn,
            "jws-comp-1": completionTxn,
            "jws-comp-1-revoked": completionRevokedTxn,
            "jws-prerefund-old": preVerifyPreRefundTxn,
            "jws-prerefund-revoked": preVerifyRefundedTxn,
            "jws-race-1": raceTxn,
          ],
          notifications: [
            "jws-note-refund-prerefund": VerifiedAppStoreNotification(
              notificationUUID: UUID().uuidString,
              notificationType: "REFUND",
              signedTransactionInfo: "jws-prerefund-revoked"
            ),
            "jws-note-refund-pass": VerifiedAppStoreNotification(
              notificationUUID: UUID().uuidString,
              notificationType: "REFUND",
              signedTransactionInfo: "jws-pass-1-revoked"
            ),
            "jws-note-reverse-pass": VerifiedAppStoreNotification(
              notificationUUID: UUID().uuidString,
              notificationType: "REFUND_REVERSED",
              signedTransactionInfo: "jws-pass-1-reversed"
            ),
            "jws-note-refund-comp": VerifiedAppStoreNotification(
              notificationUUID: UUID().uuidString,
              notificationType: "REFUND",
              signedTransactionInfo: "jws-comp-1-revoked"
            ),
          ]
        )

        // 1. Kill switch OFF (`purchasesEnabled: false`):
        //    - /v1/purchases/verify returns 403 purchasesDisabled
        //    - /v1/apple/appstore-notifications STILL processes REFUND for an unknown transaction (M2)!
        try await withApp(
          configure: { testApp in
            _ = try configure(
              testApp, store: store, clock: clock, startsBackgroundWork: false,
              registerAuthRoutes: false, passConfig: PassFeatureConfig(purchasesEnabled: false),
              appStoreVerifier: verifier)
          },
          { testApp in
            let body = try WireJSON.makeEncoder().encode(
              VerifyPurchaseRequest(signedTransactionInfo: "jws-pass-1"))
            try await testApp.testing().test(
              .POST, "v1/purchases/verify",
              beforeRequest: { req in
                req.headers.bearerAuthorization = BearerAuthorization(token: "tok-alice")
                req.headers.contentType = .json
                req.body = ByteBuffer(data: body)
              },
              afterResponse: { res async throws in
                #expect(res.status == .forbidden)
                let err = try WireJSON.makeDecoder().decode(
                  HTTPErrorResponse.self, from: Data(buffer: res.body))
                #expect(err.code == .purchasesDisabled)
              })

            // Pre-verify refund webhook succeeds even while kill switch is OFF!
            try await testApp.testing().test(
              .POST, "v1/apple/appstore-notifications",
              beforeRequest: { req in
                req.headers.contentType = .json
                req.body = ByteBuffer(string: #"{"signedPayload":"jws-note-refund-prerefund"}"#)
              },
              afterResponse: { res async in
                #expect(res.status == .ok)
              })
          })

        // 2. Unconfigured verifier returns 503 Service Unavailable on webhook (m1)
        try await withApp(
          configure: { testApp in
            _ = try configure(
              testApp, store: store, clock: clock, startsBackgroundWork: false,
              registerAuthRoutes: false, passConfig: PassFeatureConfig(purchasesEnabled: false),
              appStoreVerifier: UnconfiguredAppStoreJWSVerifier())
          },
          { testApp in
            try await testApp.testing().test(
              .POST, "v1/apple/appstore-notifications",
              beforeRequest: { req in
                req.headers.contentType = .json
                req.body = ByteBuffer(string: #"{"signedPayload":"jws-note-refund-prerefund"}"#)
              },
              afterResponse: { res async in
                #expect(res.status == .serviceUnavailable)
              })
          })

        // 3. Purchases enabled: full security, race, reversal, and account-deletion lifecycle
        try await withApp(
          configure: { testApp in
            _ = try configure(
              testApp, store: store, clock: clock, startsBackgroundWork: false,
              registerAuthRoutes: false, passConfig: PassFeatureConfig(purchasesEnabled: true),
              appStoreVerifier: verifier)
          },
          { testApp in
            // 3a. Submitting pre-refund receipt for transaction refunded BEFORE first verify -> 409 purchaseRevoked (M2)!
            let oldPrerefundBody = try WireJSON.makeEncoder().encode(
              VerifyPurchaseRequest(signedTransactionInfo: "jws-prerefund-old"))
            try await testApp.testing().test(
              .POST, "v1/purchases/verify",
              beforeRequest: { req in
                req.headers.bearerAuthorization = BearerAuthorization(token: "tok-alice")
                req.headers.contentType = .json
                req.body = ByteBuffer(data: oldPrerefundBody)
              },
              afterResponse: { res async throws in
                #expect(res.status == .conflict)
                let err = try WireJSON.makeDecoder().decode(
                  HTTPErrorResponse.self, from: Data(buffer: res.body))
                #expect(err.code == .purchaseRevoked)
              })

            // 3b. appAccountToken enforcement (M5): Bob cannot claim Alice's unclaimed receipt!
            let passBody = try WireJSON.makeEncoder().encode(
              VerifyPurchaseRequest(signedTransactionInfo: "jws-pass-1"))
            try await testApp.testing().test(
              .POST, "v1/purchases/verify",
              beforeRequest: { req in
                req.headers.bearerAuthorization = BearerAuthorization(token: "tok-bob")
                req.headers.contentType = .json
                req.body = ByteBuffer(data: passBody)
              },
              afterResponse: { res async throws in
                #expect(res.status == .conflict)
                let err = try WireJSON.makeDecoder().decode(
                  HTTPErrorResponse.self, from: Data(buffer: res.body))
                #expect(err.code == .purchaseBoundToAnotherAccount)
              })

            // 3c. Concurrent first-claim race (M1): Repeat 8 synchronized Bob-vs-Charlie races on fresh IDs
            //     -> strictly ONE wins and ONE receives `purchaseBoundToAnotherAccount` on every round!
            for round in 0..<8 {
              let roundUserA = try await insertUser(elo: 1_200, on: sql)
              let roundUserB = try await insertUser(elo: 1_200, on: sql)
              let roundTxn = VerifiedAppStoreTransaction(
                originalTransactionId: "orig-race-\(round)",
                transactionId: "txn-race-\(round)",
                bundleId: "com.surrealdente.surrealpolitik",
                productId: PassCatalog.season1.passProductId,
                environment: .production,
                appAccountToken: nil,
                purchaseDate: t0,
                signedDate: t0
              )
              let raceResults = await withTaskGroup(of: Result<UserPassLibrary, Error>.self) {
                group in
                group.addTask {
                  do {
                    return .success(
                      try await store.recordVerifiedPurchase(
                        userId: roundUserA, transaction: roundTxn, seasonId: PassCatalog.season1Id,
                        kind: .pass))
                  } catch {
                    return .failure(error)
                  }
                }
                group.addTask {
                  do {
                    return .success(
                      try await store.recordVerifiedPurchase(
                        userId: roundUserB, transaction: roundTxn, seasonId: PassCatalog.season1Id,
                        kind: .pass))
                  } catch {
                    return .failure(error)
                  }
                }
                var collected: [Result<UserPassLibrary, Error>] = []
                for await res in group { collected.append(res) }
                return collected
              }
              let raceSuccesses = raceResults.filter {
                if case .success = $0 { return true }
                return false
              }
              let raceConflicts = raceResults.filter {
                if case .failure(MatchStoreError.purchaseBoundToAnotherAccount) = $0 { return true }
                return false
              }
              #expect(raceSuccesses.count == 1)
              #expect(raceConflicts.count == 1)
              let aOwns =
                try await store.loadUserPassLibrary(userId: roundUserA).entitlementsBySeason[
                  PassCatalog.season1Id]?.ownsPass ?? false
              let bOwns =
                try await store.loadUserPassLibrary(userId: roundUserB).entitlementsBySeason[
                  PassCatalog.season1Id]?.ownsPass ?? false
              #expect(aOwns != bOwns)
            }

            // 3d. Buying $9.99 Completion BEFORE owning $2.99 Pass -> 409 passNotOwned
            let compBody = try WireJSON.makeEncoder().encode(
              VerifyPurchaseRequest(signedTransactionInfo: "jws-comp-1"))
            try await testApp.testing().test(
              .POST, "v1/purchases/verify",
              beforeRequest: { req in
                req.headers.bearerAuthorization = BearerAuthorization(token: "tok-alice")
                req.headers.contentType = .json
                req.body = ByteBuffer(data: compBody)
              },
              afterResponse: { res async throws in
                #expect(res.status == .conflict)
                let err = try WireJSON.makeDecoder().decode(
                  HTTPErrorResponse.self, from: Data(buffer: res.body))
                #expect(err.code == .passNotOwned)
              })

            // 3e. Alice buys $2.99 Pass + $9.99 Completion -> unlocks all 11 levels while keeping 1,800 pts
            try await testApp.testing().test(
              .POST, "v1/purchases/verify",
              beforeRequest: { req in
                req.headers.bearerAuthorization = BearerAuthorization(token: "tok-alice")
                req.headers.contentType = .json
                req.body = ByteBuffer(data: passBody)
              },
              afterResponse: { res async in #expect(res.status == .ok) })
            try await testApp.testing().test(
              .POST, "v1/purchases/verify",
              beforeRequest: { req in
                req.headers.bearerAuthorization = BearerAuthorization(token: "tok-alice")
                req.headers.contentType = .json
                req.body = ByteBuffer(data: compBody)
              },
              afterResponse: { res async in #expect(res.status == .ok) })

            // 3f. Refunding $2.99 Pass while $9.99 Completion is active disables BOTH (Completion requires Pass),
            //     preserves 1,800 earned pts, and REFUND_REVERSED restores BOTH cleanly (M3)!
            try await testApp.testing().test(
              .POST, "v1/apple/appstore-notifications",
              beforeRequest: { req in
                req.headers.contentType = .json
                req.body = ByteBuffer(string: #"{"signedPayload":"jws-note-refund-pass"}"#)
              },
              afterResponse: { res async in #expect(res.status == .ok) })

            let afterPassRefund = try await store.loadUserPassLibrary(userId: alice)
            let entAfterPassRefund = try #require(
              afterPassRefund.entitlementsBySeason[PassCatalog.season1Id])
            #expect(entAfterPassRefund.ownsPass == false)
            #expect(entAfterPassRefund.ownsCompletion == false)
            #expect(entAfterPassRefund.earnedPoints == 1_800)

            // REFUND_REVERSED at t2 > t1 restores Pass AND active Completion!
            try await testApp.testing().test(
              .POST, "v1/apple/appstore-notifications",
              beforeRequest: { req in
                req.headers.contentType = .json
                req.body = ByteBuffer(string: #"{"signedPayload":"jws-note-reverse-pass"}"#)
              },
              afterResponse: { res async in #expect(res.status == .ok) })

            let afterReversal = try await store.loadUserPassLibrary(userId: alice)
            let entAfterReversal = try #require(
              afterReversal.entitlementsBySeason[PassCatalog.season1Id])
            #expect(entAfterReversal.ownsPass == true)
            #expect(entAfterReversal.ownsCompletion == true)
            #expect(entAfterReversal.earnedPoints == 1_800)

            // Replaying the older t1 REFUND notification after t2 REFUND_REVERSED is ignored (monotonic signed_at)!
            try await testApp.testing().test(
              .POST, "v1/apple/appstore-notifications",
              beforeRequest: { req in
                req.headers.contentType = .json
                req.body = ByteBuffer(string: #"{"signedPayload":"jws-note-refund-pass"}"#)
              },
              afterResponse: { res async in #expect(res.status == .ok) })
            let stillActive = try await store.loadUserPassLibrary(userId: alice)
            #expect(stillActive.entitlementsBySeason[PassCatalog.season1Id]?.ownsPass == true)

            // 3g. Refund $9.99 Completion at t3 -> drops Alice back to Stage 5 (1,800 earned EXP + Pass intact)
            try await testApp.testing().test(
              .POST, "v1/apple/appstore-notifications",
              beforeRequest: { req in
                req.headers.contentType = .json
                req.body = ByteBuffer(string: #"{"signedPayload":"jws-note-refund-comp"}"#)
              },
              afterResponse: { res async in #expect(res.status == .ok) })

            let afterCompRefund = try await store.loadUserPassLibrary(userId: alice)
            let entAfterCompRefund = try #require(
              afterCompRefund.entitlementsBySeason[PassCatalog.season1Id])
            #expect(entAfterCompRefund.ownsPass == true)
            #expect(entAfterCompRefund.ownsCompletion == false)
            #expect(PassProgressEngine.effectiveLevel(for: entAfterCompRefund) == 5)

            // 3h. Invalid V2 signature -> 401 unauthorized
            try await testApp.testing().test(
              .POST, "v1/apple/appstore-notifications",
              beforeRequest: { req in
                req.headers.contentType = .json
                req.body = ByteBuffer(string: #"{"signedPayload":"forged-jws"}"#)
              },
              afterResponse: { res async in #expect(res.status == .unauthorized) })

            // 3i. Account Deletion + Restore Purchases Rebind (Guideline 5.1.1(v) + 3.1.1 + m4):
            _ = try await store.deleteAccount(userId: alice, enqueueRevocation: false)
            let detachedRow = try await sql.raw(
              """
              SELECT user_id, app_account_token, status
              FROM purchase_transactions
              WHERE original_transaction_id = 'orig-pass-1'
              """
            ).first()
            #expect(try #require(detachedRow).decode(column: "user_id", as: UUID?.self) == nil)
            #expect(
              try #require(detachedRow).decode(column: "app_account_token", as: UUID?.self) == nil)

            // Restoring the ACTIVE Pass on `aliceNew` succeeds AND does NOT write deleted `alice` UUID back into app_account_token (m4)!
            try await testApp.testing().test(
              .POST, "v1/purchases/verify",
              beforeRequest: { req in
                req.headers.bearerAuthorization = BearerAuthorization(token: "tok-alice-new")
                req.headers.contentType = .json
                req.body = ByteBuffer(data: passBody)
              },
              afterResponse: { res async throws in
                #expect(res.status == .ok)
                let status = try WireJSON.makeDecoder().decode(
                  PassStatusResponse.self, from: Data(buffer: res.body))
                let s1 = try #require(
                  status.entitlements.first { $0.seasonId == PassCatalog.season1Id })
                #expect(s1.ownsPass == true)
              })
            let reboundToken = try await sql.raw(
              "SELECT app_account_token FROM purchase_transactions WHERE original_transaction_id = 'orig-pass-1'"
            ).first()
            #expect(
              try #require(reboundToken).decode(column: "app_account_token", as: UUID?.self) == nil)

            // Restoring the REVOKED Completion on `aliceNew` after deletion is still rejected (409 purchaseRevoked)!
            try await testApp.testing().test(
              .POST, "v1/purchases/verify",
              beforeRequest: { req in
                req.headers.bearerAuthorization = BearerAuthorization(token: "tok-alice-new")
                req.headers.contentType = .json
                req.body = ByteBuffer(data: compBody)
              },
              afterResponse: { res async throws in
                #expect(res.status == .conflict)
                let err = try WireJSON.makeDecoder().decode(
                  HTTPErrorResponse.self, from: Data(buffer: res.body))
                #expect(err.code == .purchaseRevoked)
              })
          })

        // 4. Store failure during webhook returns 503 Service Unavailable (m1)
        struct FailingRevocationStore: MatchStore {
          let base: PostgresMatchStore
          struct SyntheticDBError: Error {}
          func createMatch(_ input: NewMatchInput) async throws -> CreatedMatchRecord {
            try await base.createMatch(input)
          }
          func recordFirstPick(_ write: FirstPickWrite) async throws {
            try await base.recordFirstPick(write)
          }
          func resolveTurn(_ write: TurnResolutionWrite) async throws -> TurnResolutionReceipt {
            try await base.resolveTurn(write)
          }
          @discardableResult
          func recordQuitForfeit(_ write: QuitForfeitWrite) async throws -> MatchRatingChanges? {
            try await base.recordQuitForfeit(write)
          }
          func takeoverMatch(
            matchId: UUID, newOwnerInstance: UUID, resumeWindowMs: Int
          ) async throws -> TakeoverResult {
            try await base.takeoverMatch(
              matchId: matchId, newOwnerInstance: newOwnerInstance, resumeWindowMs: resumeWindowMs)
          }
          func loadMatch(matchId: UUID) async throws -> PersistedMatchBundle {
            try await base.loadMatch(matchId: matchId)
          }
          func findActiveMatch(for userId: UUID) async throws -> UUID? {
            try await base.findActiveMatch(for: userId)
          }
          func claimDeployGeneration() async throws -> Int64 {
            try await base.claimDeployGeneration()
          }
          func currentDeployGeneration() async throws -> Int64 {
            try await base.currentDeployGeneration()
          }
          func findOrphanedMatches(slackSeconds: Int, limit: Int) async throws -> [UUID] {
            try await base.findOrphanedMatches(slackSeconds: slackSeconds, limit: limit)
          }
          func runSeasonRollover(minimumMatches: Int) async throws -> SeasonRolloverOutcome {
            try await base.runSeasonRollover(minimumMatches: minimumMatches)
          }
          func authenticateSession(bearerToken: String) async throws -> AuthenticatedUser? {
            try await base.authenticateSession(bearerToken: bearerToken)
          }
          func isSessionActive(tokenHash: Data) async throws -> Bool {
            try await base.isSessionActive(tokenHash: tokenHash)
          }
          func loadUserRating(userId: UUID) async throws -> Int? {
            try await base.loadUserRating(userId: userId)
          }
          func loadUserQueueInfo(userId: UUID) async throws -> UserQueueInfo? {
            try await base.loadUserQueueInfo(userId: userId)
          }
          func loadUserPassLibrary(userId: UUID) async throws -> UserPassLibrary {
            try await base.loadUserPassLibrary(userId: userId)
          }
          func setActivePass(userId: UUID, seasonId: String) async throws -> UserPassLibrary {
            try await base.setActivePass(userId: userId, seasonId: seasonId)
          }
          func claimPassRewards(
            userId: UUID, seasonId: String, track: PassTrackKind?, level: Int?, claimAll: Bool
          ) async throws -> UserPassLibrary {
            try await base.claimPassRewards(
              userId: userId, seasonId: seasonId, track: track, level: level, claimAll: claimAll)
          }
          func setPassSeasonOffer(
            seasonId: String, offerState: PassSeasonOfferState, specialStartsAt: Date?,
            specialEndsAt: Date?
          ) async throws {
            try await base.setPassSeasonOffer(
              seasonId: seasonId, offerState: offerState, specialStartsAt: specialStartsAt,
              specialEndsAt: specialEndsAt)
          }
          func grantPassEntitlement(
            userId: UUID, seasonId: String, ownsPass: Bool, ownsCompletion: Bool
          ) async throws -> UserPassLibrary {
            try await base.grantPassEntitlement(
              userId: userId, seasonId: seasonId, ownsPass: ownsPass, ownsCompletion: ownsCompletion
            )
          }
          func recordVerifiedPurchase(
            userId: UUID, transaction: VerifiedAppStoreTransaction, seasonId: String,
            kind: PurchaseKind
          ) async throws -> UserPassLibrary {
            try await base.recordVerifiedPurchase(
              userId: userId, transaction: transaction, seasonId: seasonId, kind: kind)
          }
          @discardableResult
          func applyPurchaseRevocation(
            transaction: VerifiedAppStoreTransaction, seasonId: String, kind: PurchaseKind,
            revokedAt: Date
          ) async throws -> UUID? {
            throw SyntheticDBError()
          }
          @discardableResult
          func applyPurchaseReversal(
            transaction: VerifiedAppStoreTransaction, seasonId: String, kind: PurchaseKind
          ) async throws -> UUID? {
            throw SyntheticDBError()
          }
          func storeAuthNonce(hash: Data, ttlSeconds: Int) async throws -> Date {
            try await base.storeAuthNonce(hash: hash, ttlSeconds: ttlSeconds)
          }
          func consumeAuthNonce(hash: Data) async throws -> Bool {
            try await base.consumeAuthNonce(hash: hash)
          }
          @discardableResult
          func purgeExpiredAuthNonces() async throws -> Int {
            try await base.purgeExpiredAuthNonces()
          }
          func signInWithApple(
            appleSub: String, appleSubHMAC: Data?, encryptedRefreshToken: Data,
            tokenKeyVersion: Int16, sessionTokenHash: Data, sessionLifetimeDays: Int
          ) async throws -> AppleSignInResult {
            try await base.signInWithApple(
              appleSub: appleSub, appleSubHMAC: appleSubHMAC,
              encryptedRefreshToken: encryptedRefreshToken,
              tokenKeyVersion: tokenKeyVersion, sessionTokenHash: sessionTokenHash,
              sessionLifetimeDays: sessionLifetimeDays)
          }
          func verifySchemaReady() async throws { try await base.verifySchemaReady() }
          func isSubjectSuspended(subjectHMAC: Data) async throws -> Bool {
            try await base.isSubjectSuspended(subjectHMAC: subjectHMAC)
          }
          func findSubjectHMAC(forUserId userId: UUID) async throws -> Data? {
            try await base.findSubjectHMAC(forUserId: userId)
          }
          func suspendSubject(subjectHMAC: Data, reason: String, expiresAt: Date?) async throws {
            try await base.suspendSubject(
              subjectHMAC: subjectHMAC, reason: reason, expiresAt: expiresAt)
          }
          func unsuspendSubject(subjectHMAC: Data) async throws -> Bool {
            try await base.unsuspendSubject(subjectHMAC: subjectHMAC)
          }
          func listPlayerReports(limit: Int) async throws -> [ModerationReportRecord] {
            try await base.listPlayerReports(limit: limit)
          }
          func purgeExpiredSessions() async throws -> Int { try await base.purgeExpiredSessions() }
          func deadLetterAppleRevocation(id: UUID, reason: String) async throws {
            try await base.deadLetterAppleRevocation(id: id, reason: reason)
          }
          func listDeadLetterAppleRevocations(limit: Int) async throws
            -> [DeadLetterRevocationRecord]
          {
            try await base.listDeadLetterAppleRevocations(limit: limit)
          }
          func replayDeadLetterAppleRevocations(id: UUID?) async throws -> Int {
            try await base.replayDeadLetterAppleRevocations(id: id)
          }
          func updateAccountBases(userId: UUID, bases: CategoryBaseProfile) async throws
            -> AccountProfile
          {
            try await base.updateAccountBases(userId: userId, bases: bases)
          }
          func loadOrBindUserBases(userId: UUID, candidateBases: CategoryBaseProfile) async throws
            -> CategoryBaseProfile
          {
            try await base.loadOrBindUserBases(userId: userId, candidateBases: candidateBases)
          }
          func revokeSession(bearerToken: String) async throws {
            try await base.revokeSession(bearerToken: bearerToken)
          }
          @discardableResult
          func revokeAllSessions(for userId: UUID, createdBefore: Date?) async throws -> Int {
            try await base.revokeAllSessions(for: userId, createdBefore: createdBefore)
          }
          func loadAccountProfile(userId: UUID) async throws -> AccountProfile? {
            try await base.loadAccountProfile(userId: userId)
          }
          func updateUsername(userId: UUID, username: String) async throws -> AccountProfile {
            try await base.updateUsername(userId: userId, username: username)
          }
          func updateConsent(userId: UUID, version: Int) async throws -> AccountProfile {
            try await base.updateConsent(userId: userId, version: version)
          }
          func withdrawConsent(userId: UUID) async throws -> AccountProfile {
            try await base.withdrawConsent(userId: userId)
          }
          func findUserId(byAppleSub appleSub: String) async throws -> UUID? {
            try await base.findUserId(byAppleSub: appleSub)
          }
          func deleteAccount(userId: UUID, enqueueRevocation: Bool) async throws
            -> UserDeletionOutcome
          {
            try await base.deleteAccount(userId: userId, enqueueRevocation: enqueueRevocation)
          }
          func claimDueAppleRevocations(limit: Int, leaseSeconds: Int) async throws
            -> [AppleRevocationRecord]
          {
            try await base.claimDueAppleRevocations(limit: limit, leaseSeconds: leaseSeconds)
          }
          func claimAppleRevocation(id: UUID, leaseSeconds: Int) async throws
            -> AppleRevocationRecord?
          {
            try await base.claimAppleRevocation(id: id, leaseSeconds: leaseSeconds)
          }
          func deleteAppleRevocation(id: UUID) async throws {
            try await base.deleteAppleRevocation(id: id)
          }
          func recordAppleRevocationFailure(
            id: UUID, nextAttemptDelaySeconds: Int, incrementAttempts: Bool
          ) async throws {
            try await base.recordAppleRevocationFailure(
              id: id, nextAttemptDelaySeconds: nextAttemptDelaySeconds,
              incrementAttempts: incrementAttempts)
          }
          func loadPlayerReportCard(userId: UUID) async throws -> PlayerReportCard {
            try await base.loadPlayerReportCard(userId: userId)
          }
          func loadYourStats(userId: UUID) async throws -> WireYourStatsResponse {
            try await base.loadYourStats(userId: userId)
          }
          func loadPlayerProfile(targetUserId: UUID, viewerUserId: UUID) async throws
            -> WirePlayerProfileResponse?
          {
            try await base.loadPlayerProfile(targetUserId: targetUserId, viewerUserId: viewerUserId)
          }
          func submitPlayerReport(
            reporterId: UUID, reportedId: UUID, reason: WireReportReason, details: String?
          ) async throws -> UUID {
            try await base.submitPlayerReport(
              reporterId: reporterId, reportedId: reportedId, reason: reason, details: details)
          }
          func blockPlayer(blockerId: UUID, blockedId: UUID) async throws {
            try await base.blockPlayer(blockerId: blockerId, blockedId: blockedId)
          }
          func unblockPlayer(blockerId: UUID, blockedId: UUID) async throws {
            try await base.unblockPlayer(blockerId: blockerId, blockedId: blockedId)
          }
          func loadBlockedPlayers(userId: UUID) async throws -> BlockedPlayersResponse {
            try await base.loadBlockedPlayers(userId: userId)
          }
          func areUsersBlocked(_ a: UUID, _ b: UUID) async throws -> Bool {
            try await base.areUsersBlocked(a, b)
          }
          func countPriorRatedSeriesLast24h(between a: UUID, and b: UUID, excludingSeriesId: UUID?)
            async throws -> Int
          {
            try await base.countPriorRatedSeriesLast24h(
              between: a, and: b, excludingSeriesId: excludingSeriesId)
          }
          func loadLatestPartyMultiplierRanks() async throws -> (
            snapshotId: Int64?, ranks: [String: Int]
          ) {
            try await base.loadLatestPartyMultiplierRanks()
          }
          func loadElectionStandings(seasonId: String?, viewerUserId: UUID) async throws
            -> ElectionStandingsResponse
          {
            try await base.loadElectionStandings(seasonId: seasonId, viewerUserId: viewerUserId)
          }
          func switchParty(userId: UUID, partyId: String, bases: CategoryBaseProfile) async throws
            -> SwitchPartyResponse
          {
            try await base.switchParty(userId: userId, partyId: partyId, bases: bases)
          }
          func createFriendChallenge(
            challengerId: UUID, bases: CategoryBaseProfile, partyId: String, look: CandidateLook,
            stageLook: StageLook?
          ) async throws -> CreateFriendChallengeResponse {
            try await base.createFriendChallenge(
              challengerId: challengerId, bases: bases, partyId: partyId, look: look,
              stageLook: stageLook)
          }
          func loadFriendChallengeStatus(code: String, viewerUserId: UUID) async throws
            -> (response: FriendChallengeStatusResponse, etag: String)
          {
            try await base.loadFriendChallengeStatus(code: code, viewerUserId: viewerUserId)
          }
          func acceptFriendChallenge(
            code: String, redeemerId: UUID, bases: CategoryBaseProfile, partyId: String,
            look: CandidateLook, stageLook: StageLook?, ownerInstance: UUID, rules: RuleSet,
            schedule: TopicSchedule, stageHostSeat: PlayerSeat?, introMs: Int, revealMs: Int,
            graceMs: Int
          ) async throws -> AcceptFriendChallengeResponse {
            try await base.acceptFriendChallenge(
              code: code, redeemerId: redeemerId, bases: bases, partyId: partyId, look: look,
              stageLook: stageLook, ownerInstance: ownerInstance, rules: rules, schedule: schedule,
              stageHostSeat: stageHostSeat, introMs: introMs, revealMs: revealMs, graceMs: graceMs)
          }
          func cancelFriendChallenge(code: String, challengerId: UUID) async throws {
            try await base.cancelFriendChallenge(code: code, challengerId: challengerId)
          }
          func markSeatJoined(matchId: UUID, roomEpoch: Int, seat: PlayerSeat) async throws {
            try await base.markSeatJoined(matchId: matchId, roomEpoch: roomEpoch, seat: seat)
          }
          @discardableResult
          func purgeExpiredFriendChallenges() async throws -> Int {
            try await base.purgeExpiredFriendChallenges()
          }
          #if DEBUG
            func createDebugTestSession(
              handle: String, withConsent: Bool, sessionTokenHash: Data, sessionLifetimeDays: Int
            ) async throws -> AppleSignInResult {
              try await base.createDebugTestSession(
                handle: handle, withConsent: withConsent, sessionTokenHash: sessionTokenHash,
                sessionLifetimeDays: sessionLifetimeDays)
            }
          #endif
        }

        try await withApp(
          configure: { testApp in
            _ = try configure(
              testApp, store: FailingRevocationStore(base: store), clock: clock,
              startsBackgroundWork: false, registerAuthRoutes: false,
              passConfig: PassFeatureConfig(purchasesEnabled: true), appStoreVerifier: verifier)
          },
          { testApp in
            try await testApp.testing().test(
              .POST, "v1/apple/appstore-notifications",
              beforeRequest: { req in
                req.headers.contentType = .json
                req.body = ByteBuffer(string: #"{"signedPayload":"jws-note-refund-comp"}"#)
              },
              afterResponse: { res async in
                #expect(res.status == .serviceUnavailable)
              })
          })
      }
    }

    @Test(
      "Disabling allowSandboxReceipts hides Sandbox-only purchase rows in loadUserPassLibrary and recomputeUserPassFromTransactions while preserving Production entitlements"
    )
    func sandboxEntitlementIsolationWhenSandboxDisabled() async throws {
      try await withPostgres { app, sql in
        let sandboxAllowedStore = PostgresMatchStore(
          database: { app.db(.psql) }, allowSandboxReceipts: true)
        let prodOnlyStore = PostgresMatchStore(
          database: { app.db(.psql) }, allowSandboxReceipts: false)

        let sandboxUser = try await insertUser(elo: 1_200, on: sql)
        let prodUser = try await insertUser(elo: 1_200, on: sql)
        let now = Date()

        let sandboxTxn = VerifiedAppStoreTransaction(
          originalTransactionId: "orig-sbx-iso-1",
          transactionId: "txn-sbx-iso-1",
          bundleId: "com.surrealdente.surrealpolitik",
          productId: PassCatalog.season1.passProductId,
          environment: .sandbox,
          appAccountToken: sandboxUser,
          purchaseDate: now,
          signedDate: now
        )
        _ = try await sandboxAllowedStore.recordVerifiedPurchase(
          userId: sandboxUser,
          transaction: sandboxTxn,
          seasonId: PassCatalog.season1Id,
          kind: .pass
        )

        let prodTxn = VerifiedAppStoreTransaction(
          originalTransactionId: "orig-prod-iso-1",
          transactionId: "txn-prod-iso-1",
          bundleId: "com.surrealdente.surrealpolitik",
          productId: PassCatalog.season1.passProductId,
          environment: .production,
          appAccountToken: prodUser,
          purchaseDate: now,
          signedDate: now
        )
        _ = try await sandboxAllowedStore.recordVerifiedPurchase(
          userId: prodUser,
          transaction: prodTxn,
          seasonId: PassCatalog.season1Id,
          kind: .pass
        )

        let sbxCompletionTxn = VerifiedAppStoreTransaction(
          originalTransactionId: "orig-sbx-iso-comp",
          transactionId: "txn-sbx-iso-comp-1",
          bundleId: "com.surrealdente.surrealpolitik",
          productId: PassCatalog.season1.completionProductId,
          environment: .sandbox,
          appAccountToken: sandboxUser,
          purchaseDate: now,
          signedDate: now
        )
        _ = try await sandboxAllowedStore.recordVerifiedPurchase(
          userId: sandboxUser,
          transaction: sbxCompletionTxn,
          seasonId: PassCatalog.season1Id,
          kind: .completion
        )

        // While sandbox receipts are enabled (App Review), both users see ownsPass == true.
        let sbxWhileEnabled = try await sandboxAllowedStore.loadUserPassLibrary(userId: sandboxUser)
        #expect(sbxWhileEnabled.entitlementsBySeason[PassCatalog.season1Id]?.ownsPass == true)
        #expect(sbxWhileEnabled.entitlementsBySeason[PassCatalog.season1Id]?.ownsCompletion == true)

        // Once sandbox receipts are disabled post-review, Sandbox-only entitlement is hidden on read...
        let sbxAfterDisable = try await prodOnlyStore.loadUserPassLibrary(userId: sandboxUser)
        #expect(sbxAfterDisable.entitlementsBySeason[PassCatalog.season1Id]?.ownsPass == false)
        #expect(
          sbxAfterDisable.entitlementsBySeason[PassCatalog.season1Id]?.ownsCompletion == false)

        // ...Production entitlements remain active...
        let prodAfterDisable = try await prodOnlyStore.loadUserPassLibrary(userId: prodUser)
        #expect(prodAfterDisable.entitlementsBySeason[PassCatalog.season1Id]?.ownsPass == true)

        // ...and attempting to buy Production Completion atop a disabled Sandbox Pass fails with passNotOwned.
        let prodCompOnSbxPass = VerifiedAppStoreTransaction(
          originalTransactionId: "orig-prod-comp-on-sbx",
          transactionId: "txn-prod-comp-on-sbx",
          bundleId: "com.surrealdente.surrealpolitik",
          productId: PassCatalog.season1.completionProductId,
          environment: .production,
          appAccountToken: sandboxUser,
          purchaseDate: now.addingTimeInterval(5),
          signedDate: now.addingTimeInterval(5)
        )
        await #expect(throws: MatchStoreError.passNotOwned) {
          _ = try await prodOnlyStore.recordVerifiedPurchase(
            userId: sandboxUser,
            transaction: prodCompOnSbxPass,
            seasonId: PassCatalog.season1Id,
            kind: .completion
          )
        }

        // Revoking the Sandbox Completion triggers recomputeUserPassFromTransactions under prodOnlyStore,
        // which ignores the remaining active Sandbox Pass row and drops user_passes.owns_pass to false!
        let sbxCompletionRefund = VerifiedAppStoreTransaction(
          originalTransactionId: "orig-sbx-iso-comp",
          transactionId: "txn-sbx-iso-comp-2",
          bundleId: "com.surrealdente.surrealpolitik",
          productId: PassCatalog.season1.completionProductId,
          environment: .sandbox,
          appAccountToken: sandboxUser,
          purchaseDate: now,
          revocationDate: now.addingTimeInterval(10),
          signedDate: now.addingTimeInterval(10)
        )
        _ = try await prodOnlyStore.applyPurchaseRevocation(
          transaction: sbxCompletionRefund,
          seasonId: PassCatalog.season1Id,
          kind: .completion,
          revokedAt: now.addingTimeInterval(10)
        )
        let dbOwnsPass = try await sql.raw(
          "SELECT owns_pass FROM user_passes WHERE user_id = \(bind: sandboxUser) AND season_id = \(bind: PassCatalog.season1Id)"
        ).first(decodingColumn: "owns_pass", as: Bool.self)
        #expect(dbOwnsPass == false)
      }
    }
  }
}
