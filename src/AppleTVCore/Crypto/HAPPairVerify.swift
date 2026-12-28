import CryptoKit
import Foundation

/// HAP `Pair-Verify` M1–M4 client state machine over Companion Link (`PV_Start` / `PV_Next`).
/// Establishes ephemeral X25519 shared secret, verifies mutual Ed25519 signatures, and
/// derives directional `CompanionCipher` keys.
public final class PairVerifyClient: @unchecked Sendable {
    private let credentials: PairingCredentials
    private let ephemeralPrivateKey = Curve25519.KeyAgreement.PrivateKey()
    private var sharedSecret: Data?

    public init(credentials: PairingCredentials) {
        self.credentials = credentials
    }

    /// M1: Send ephemeral X25519 public key (`_auTy = 4`, `State = 1`).
    public func makeM1Frame() throws -> CompanionFrame {
        let tlv = TLV8Codec.encode([
            (.state, Data([0x01])),
            (.publicKey, ephemeralPrivateKey.publicKey.rawRepresentation)
        ])
        let payload = try OPACKCodec.encode(.dictionary([
            .string("_pd"): .data(tlv),
            .string("_auTy"): .uint(4)
        ]))
        return CompanionFrame(type: .pvStart, payload: payload)
    }

    /// M2→M3: Verify Apple TV's Ed25519 signature over `(tvPub || tvID || clientPub)` and
    /// return encrypted controller Ed25519 signature frame.
    public func processM2AndMakeM3(_ m2Frame: CompanionFrame) throws -> CompanionFrame {
        let dict = try OPACKCodec.decodeDictionary(m2Frame.payload)
        guard let pd = dict[.string("_pd")]?.dataValue else {
            throw AppleTVError.authenticationFailed(message: "Missing _pd in Pair-Verify M2")
        }
        let outerTLV = try TLV8Codec.decodeTags(pd)
        if let err = outerTLV[.error]?.first {
            throw AppleTVError.authenticationFailed(message: "Pair-Verify M2 error code: \(err)")
        }
        guard
            let tvCurvePubData = outerTLV[.publicKey],
            let encrypted = outerTLV[.encryptedData]
        else {
            throw AppleTVError.authenticationFailed(message: "Incomplete Pair-Verify M2 payload")
        }

        let tvCurvePub: Curve25519.KeyAgreement.PublicKey
        do {
            tvCurvePub = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: tvCurvePubData)
        } catch {
            throw AppleTVError.authenticationFailed(message: "Invalid TV X25519 public key")
        }
        let secret = try ephemeralPrivateKey.sharedSecretFromKeyAgreement(with: tvCurvePub)
        let secretData = secret.withUnsafeBytes { Data($0) }
        sharedSecret = secretData

        let verifyKey = HAPCrypto.hkdfSHA512(
            ikm: secretData,
            salt: "Pair-Verify-Encrypt-Salt",
            info: "Pair-Verify-Encrypt-Info"
        )
        let decrypted = try HAPCrypto.chaChaOpen(
            combined: encrypted,
            key: verifyKey,
            nonce: HAPCrypto.paddedNonce(ascii8: "PV-Msg02")
        )
        let innerTLV = try TLV8Codec.decodeTags(decrypted)
        guard
            let tvIDData = innerTLV[.identifier],
            let tvSig = innerTLV[.signature]
        else {
            throw AppleTVError.authenticationFailed(message: "Missing TV identity/signature in M2")
        }

        // Verify device identifier matches stored Apple TV HAP accessory identity
        if let tvID = String(data: tvIDData, encoding: .utf8), tvID != credentials.accessoryID {
            throw AppleTVError.authenticationFailed(message: "Apple TV identity mismatch during Pair-Verify")
        }

        let clientCurvePubData = ephemeralPrivateKey.publicKey.rawRepresentation
        var tvVerifyInfo = Data()
        tvVerifyInfo.append(tvCurvePubData)
        tvVerifyInfo.append(tvIDData)
        tvVerifyInfo.append(clientCurvePubData)

        let tvSigningPub: Curve25519.Signing.PublicKey
        do {
            tvSigningPub = try Curve25519.Signing.PublicKey(rawRepresentation: credentials.accessoryEd25519PublicKey)
        } catch {
            throw AppleTVError.authenticationFailed(message: "Invalid stored TV Ed25519 public key")
        }
        guard tvSigningPub.isValidSignature(tvSig, for: tvVerifyInfo) else {
            throw AppleTVError.authenticationFailed(message: "Apple TV signature verification failed")
        }

        // Sign controller proof `(clientCurvePub || controllerID || tvCurvePub)`
        let controllerSigningKey: Curve25519.Signing.PrivateKey
        do {
            controllerSigningKey = try Curve25519.Signing.PrivateKey(
                rawRepresentation: credentials.controllerEd25519PrivateKey
            )
        } catch {
            throw AppleTVError.authenticationFailed(message: "Invalid stored controller Ed25519 private key")
        }
        let controllerIDData = Data(credentials.controllerID.utf8)
        var clientSignInfo = Data()
        clientSignInfo.append(clientCurvePubData)
        clientSignInfo.append(controllerIDData)
        clientSignInfo.append(tvCurvePubData)
        let signature = try controllerSigningKey.signature(for: clientSignInfo)

        let responseInnerTLV = TLV8Codec.encode([
            (.identifier, controllerIDData),
            (.signature, signature)
        ])
        let responseEncrypted = try HAPCrypto.chaChaSeal(
            plaintext: responseInnerTLV,
            key: verifyKey,
            nonce: HAPCrypto.paddedNonce(ascii8: "PV-Msg03")
        )
        let responseOuterTLV = TLV8Codec.encode([
            (.state, Data([0x03])),
            (.encryptedData, responseEncrypted)
        ])
        let payload = try OPACKCodec.encode(.dictionary([
            .string("_pd"): .data(responseOuterTLV)
        ]))
        return CompanionFrame(type: .pvNext, payload: payload)
    }

    /// M4: Confirm `State=4` with no error tag and return initialized directional `CompanionCipher`.
    public func processM4(_ m4Frame: CompanionFrame) throws -> CompanionCipher {
        let dict = try OPACKCodec.decodeDictionary(m4Frame.payload)
        guard let pd = dict[.string("_pd")]?.dataValue else {
            throw AppleTVError.authenticationFailed(message: "Missing _pd in Pair-Verify M4")
        }
        let tlv = try TLV8Codec.decodeTags(pd)
        if let err = tlv[.error]?.first {
            throw AppleTVError.authenticationFailed(message: "Pair-Verify M4 error code: \(err)")
        }
        guard tlv[.state]?.first == 0x04 else {
            throw AppleTVError.authenticationFailed(message: "Unexpected Pair-Verify M4 state")
        }
        guard let secretData = sharedSecret else {
            throw AppleTVError.authenticationFailed(message: "Missing Pair-Verify shared secret")
        }
        return CompanionCipher.forClient(sharedSecret: secretData)
    }
}
