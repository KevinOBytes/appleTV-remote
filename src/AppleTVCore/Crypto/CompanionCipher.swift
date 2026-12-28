import CryptoKit
import Foundation

/// Stateful directional ChaCha20-Poly1305 AEAD cipher for Companion `E_OPACK` (`0x08`) frames.
/// Maintains independent monotonically increasing 64-bit counters per direction.
public struct CompanionCipher: Sendable {
    public static let authTagLength = 16

    private let encryptKey: SymmetricKey
    private let decryptKey: SymmetricKey
    private var sendCounter: UInt64 = 0
    private var recvCounter: UInt64 = 0

    public init(encryptKey: SymmetricKey, decryptKey: SymmetricKey) {
        self.encryptKey = encryptKey
        self.decryptKey = decryptKey
    }

    /// Derives directional Companion transport keys using HKDF-SHA512 with empty salt
    /// and info strings `"ClientEncrypt-main"` / `"ServerEncrypt-main"`.
    public static func forClient(sharedSecret: Data) -> CompanionCipher {
        let outKey = HAPCrypto.hkdfSHA512(ikm: sharedSecret, salt: Data(), info: "ClientEncrypt-main")
        let inKey = HAPCrypto.hkdfSHA512(ikm: sharedSecret, salt: Data(), info: "ServerEncrypt-main")
        return CompanionCipher(encryptKey: outKey, decryptKey: inKey)
    }

    /// Derives mirror keys for a simulated Apple TV server endpoint.
    public static func forServer(sharedSecret: Data) -> CompanionCipher {
        let inKey = HAPCrypto.hkdfSHA512(ikm: sharedSecret, salt: Data(), info: "ClientEncrypt-main")
        let outKey = HAPCrypto.hkdfSHA512(ikm: sharedSecret, salt: Data(), info: "ServerEncrypt-main")
        return CompanionCipher(encryptKey: outKey, decryptKey: inKey)
    }

    /// Encrypts an OPACK payload into a complete `E_OPACK` (`0x08`) wire frame using
    /// the 4-byte frame header as AAD and incrementing `sendCounter`.
    public mutating func encryptFrame(payload: Data) throws -> CompanionFrame {
        let encryptedLength = payload.count + Self.authTagLength
        let header = try CompanionFrame.encodeHeader(type: .eOpack, payloadLength: encryptedLength)
        let nonce = try HAPCrypto.counterNonce(sendCounter)
        sendCounter &+= 1
        let sealed = try HAPCrypto.chaChaSeal(plaintext: payload, key: encryptKey, nonce: nonce, aad: header)
        return CompanionFrame(type: .eOpack, payload: sealed)
    }

    /// Decrypts an incoming `E_OPACK` (`0x08`) wire frame using the 4-byte frame header
    /// as AAD and incrementing `recvCounter`. Throws on any tamper, replay, or tag error.
    public mutating func decryptFrame(_ frame: CompanionFrame) throws -> Data {
        guard frame.type == .eOpack else {
            throw AppleTVError.authenticationFailed(message: "Expected E_OPACK frame, got \(frame.type)")
        }
        let header = try CompanionFrame.encodeHeader(type: .eOpack, payloadLength: frame.payload.count)
        let nonce = try HAPCrypto.counterNonce(recvCounter)
        recvCounter &+= 1
        return try HAPCrypto.chaChaOpen(combined: frame.payload, key: decryptKey, nonce: nonce, aad: header)
    }
}
