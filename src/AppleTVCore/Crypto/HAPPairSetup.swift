import Crypto
import CryptoKit
import Foundation
import SRP

/// HAP `Pair-Setup` M1–M6 client state machine over Companion Link (`PS_Start` / `PS_Next`).
/// Uses vetted `adam-fowler/swift-srp` (RFC 5054 `N3072`, `SHA-512`, username `"Pair-Setup"`).
public final class PairSetupClient: @unchecked Sendable {
    public let controllerID: String
    public let controllerName: String
    private let signingKey: Curve25519.Signing.PrivateKey
    private let srpClient: SRPClient<Crypto.SHA512>
    private let srpKeyPair: SRPKeyPair
    private var serverSalt: Data?
    private var serverPublicKey: Data?
    private var sessionSharedSecret: Data?
    private var encryptionKey: SymmetricKey?

    public init(
        controllerID: String = UUID().uuidString.uppercased(),
        controllerName: String = "AppleTV Remote"
    ) {
        self.controllerID = controllerID
        self.controllerName = controllerName
        self.signingKey = Curve25519.Signing.PrivateKey()
        let config = SRPConfiguration<Crypto.SHA512>(.N3072, padGeneratorForProof: false)
        self.srpClient = SRPClient<Crypto.SHA512>(configuration: config)
        self.srpKeyPair = srpClient.generateKeys()
    }

    /// M1: Initiate SRP Pair-Setup (`State=1, Method=0, _pwTy=1`).
    public func makeM1Frame() throws -> CompanionFrame {
        let tlv = TLV8Codec.encode([
            (.method, Data([0x00])),
            (.state, Data([0x01]))
        ])
        let payload = try OPACKCodec.encode(.dictionary([
            .string("_pd"): .data(tlv),
            .string("_pwTy"): .uint(1)
        ]))
        return CompanionFrame(type: .psStart, payload: payload)
    }

    /// M2: Parse Apple TV's SRP salt and public key `B`.
    public func processM2(_ frame: CompanionFrame) throws {
        let tlv = try extractTLV(from: frame)
        try checkHAPError(tlv)
        guard let salt = tlv[.salt], let serverPub = tlv[.publicKey] else {
            throw AppleTVError.authenticationFailed(message: "Missing SRP salt or server public key in M2")
        }
        serverSalt = salt
        serverPublicKey = serverPub
    }

    /// M3: Compute client SRP proof `M1` from the 4-digit PIN displayed on the Apple TV.
    public func makeM3Frame(pin: String) throws -> CompanionFrame {
        guard let salt = serverSalt, let serverPub = serverPublicKey else {
            throw AppleTVError.authenticationFailed(message: "M2 must be processed before M3")
        }
        let shared = try srpClient.calculateSharedSecret(
            username: "Pair-Setup",
            password: pin,
            salt: [UInt8](salt),
            clientKeys: srpKeyPair,
            serverPublicKey: SRPKey([UInt8](serverPub))
        )
        sessionSharedSecret = Data(shared.bytes)

        let proof = srpClient.calculateClientProof(
            username: "Pair-Setup",
            salt: [UInt8](salt),
            clientPublicKey: srpKeyPair.public,
            serverPublicKey: SRPKey([UInt8](serverPub)),
            sharedSecret: shared
        )
        let tlv = TLV8Codec.encode([
            (.state, Data([0x03])),
            (.publicKey, Data(srpKeyPair.public.bytes)),
            (.proof, Data(proof))
        ])
        let payload = try OPACKCodec.encode(.dictionary([
            .string("_pd"): .data(tlv)
        ]))
        return CompanionFrame(type: .psNext, payload: payload)
    }

    /// M4: Verify server's SRP proof `M2`, then construct encrypted M5 controller identity.
    public func processM4AndMakeM5(pin: String, _ m4Frame: CompanionFrame) throws -> CompanionFrame {
        let tlv = try extractTLV(from: m4Frame)
        if let errBytes = tlv[.error], let first = errBytes.first {
            if first == HAPErrorCode.authentication.rawValue {
                throw AppleTVError.invalidPIN
            }
            throw AppleTVError.authenticationFailed(message: "Pair-Setup M4 error code: \(first)")
        }
        guard
            let serverProof = tlv[.proof],
            let salt = serverSalt,
            let serverPub = serverPublicKey,
            let rawSecret = sessionSharedSecret
        else {
            throw AppleTVError.authenticationFailed(message: "Incomplete Pair-Setup M4 response")
        }

        let shared = SRPKey([UInt8](rawSecret))
        let clientProof = srpClient.calculateClientProof(
            username: "Pair-Setup",
            salt: [UInt8](salt),
            clientPublicKey: srpKeyPair.public,
            serverPublicKey: SRPKey([UInt8](serverPub)),
            sharedSecret: shared
        )
        do {
            try srpClient.verifyServerProof(
                serverProof: [UInt8](serverProof),
                clientProof: clientProof,
                clientPublicKey: srpKeyPair.public,
                sharedSecret: shared
            )
        } catch {
            throw AppleTVError.invalidPIN
        }

        let k = Data(CryptoKit.SHA512.hash(data: rawSecret))
        let controllerSignPrefix = HAPCrypto.hkdfSHA512Data(
            ikm: k,
            salt: "Pair-Setup-Controller-Sign-Salt",
            info: "Pair-Setup-Controller-Sign-Info"
        )
        let encKey = HAPCrypto.hkdfSHA512(
            ikm: k,
            salt: "Pair-Setup-Encrypt-Salt",
            info: "Pair-Setup-Encrypt-Info"
        )
        encryptionKey = encKey

        let controllerIDBytes = Data(controllerID.utf8)
        let controllerPub = signingKey.publicKey.rawRepresentation
        var signPayload = Data()
        signPayload.append(controllerSignPrefix)
        signPayload.append(controllerIDBytes)
        signPayload.append(controllerPub)
        let signature = try signingKey.signature(for: signPayload)

        let nameOPACK = try OPACKCodec.encode(.dictionary([
            .string("name"): .string(controllerName)
        ]))
        let innerTLV = TLV8Codec.encode([
            (.identifier, controllerIDBytes),
            (.publicKey, controllerPub),
            (.signature, signature),
            (.name, nameOPACK)
        ])
        let nonce = try HAPCrypto.paddedNonce(ascii8: "PS-Msg05")
        let encrypted = try HAPCrypto.chaChaSeal(plaintext: innerTLV, key: encKey, nonce: nonce)

        let outerTLV = TLV8Codec.encode([
            (.state, Data([0x05])),
            (.encryptedData, encrypted)
        ])
        let payload = try OPACKCodec.encode(.dictionary([
            .string("_pd"): .data(outerTLV)
        ]))
        return CompanionFrame(type: .psNext, payload: payload)
    }

    /// M6: Decrypt Apple TV identity, verify Ed25519 signature, and return Keychain credentials.
    /// `localDeviceID` preserves the Bonjour `AppleTVDevice.id` for Keychain lookup even when
    /// the TV's HAP M6 identity string differs.
    public func processM6(_ frame: CompanionFrame, localDeviceID: String? = nil) throws -> PairingCredentials {
        let outerTLV = try extractTLV(from: frame)
        try checkHAPError(outerTLV)
        guard
            let encrypted = outerTLV[.encryptedData],
            let encKey = encryptionKey,
            let rawSecret = sessionSharedSecret
        else {
            throw AppleTVError.authenticationFailed(message: "Missing encrypted M6 payload")
        }

        let nonce = try HAPCrypto.paddedNonce(ascii8: "PS-Msg06")
        let decrypted = try HAPCrypto.chaChaOpen(combined: encrypted, key: encKey, nonce: nonce)
        let innerTLV = try TLV8Codec.decodeTags(decrypted)

        guard
            let tvIDData = innerTLV[.identifier],
            let tvID = String(data: tvIDData, encoding: .utf8),
            let tvPubData = innerTLV[.publicKey],
            let tvSig = innerTLV[.signature]
        else {
            throw AppleTVError.authenticationFailed(message: "Incomplete identity fields in M6")
        }

        // Verify Apple TV Ed25519 signature using Pair-Setup-Accessory-Sign key
        let k = Data(CryptoKit.SHA512.hash(data: rawSecret))
        let tvSignPrefix = HAPCrypto.hkdfSHA512Data(
            ikm: k,
            salt: "Pair-Setup-Accessory-Sign-Salt",
            info: "Pair-Setup-Accessory-Sign-Info"
        )
        var verifyPayload = Data()
        verifyPayload.append(tvSignPrefix)
        verifyPayload.append(tvIDData)
        verifyPayload.append(tvPubData)

        let tvPubKey: Curve25519.Signing.PublicKey
        do {
            tvPubKey = try Curve25519.Signing.PublicKey(rawRepresentation: tvPubData)
        } catch {
            throw AppleTVError.authenticationFailed(message: "Invalid Apple TV Ed25519 public key")
        }
        guard tvPubKey.isValidSignature(tvSig, for: verifyPayload) else {
            throw AppleTVError.authenticationFailed(message: "Apple TV M6 signature verification failed")
        }

        return PairingCredentials(
            deviceID: localDeviceID ?? tvID,
            accessoryID: tvID,
            controllerID: controllerID,
            controllerEd25519PrivateKey: signingKey.rawRepresentation,
            accessoryEd25519PublicKey: tvPubData
        )
    }

    // MARK: - Helpers

    private func extractTLV(from frame: CompanionFrame) throws -> [HAPTLVTag: Data] {
        let dict = try OPACKCodec.decodeDictionary(frame.payload)
        guard let pd = dict[.string("_pd")]?.dataValue else {
            throw AppleTVError.authenticationFailed(message: "Missing _pd pairing data in Companion frame")
        }
        return try TLV8Codec.decodeTags(pd)
    }

    private func checkHAPError(_ tlv: [HAPTLVTag: Data]) throws {
        if let err = tlv[.error]?.first {
            if err == HAPErrorCode.authentication.rawValue {
                throw AppleTVError.invalidPIN
            }
            throw AppleTVError.authenticationFailed(message: "HAP pairing error code: \(err)")
        }
    }
}
