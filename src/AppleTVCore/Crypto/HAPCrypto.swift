import CryptoKit
import Foundation

/// Standards-based HomeKit Accessory Protocol (HAP) cryptographic helpers backed
/// exclusively by Apple `CryptoKit`.
public enum HAPCrypto {
    /// Derives a symmetric key using HKDF-SHA512.
    public static func hkdfSHA512(
        ikm: Data,
        salt: Data,
        info: String,
        outputByteCount: Int = 32
    ) -> SymmetricKey {
        HKDF<SHA512>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: ikm),
            salt: salt,
            info: Data(info.utf8),
            outputByteCount: outputByteCount
        )
    }

    public static func hkdfSHA512(
        ikm: Data,
        salt: String,
        info: String,
        outputByteCount: Int = 32
    ) -> SymmetricKey {
        hkdfSHA512(ikm: ikm, salt: Data(salt.utf8), info: info, outputByteCount: outputByteCount)
    }

    public static func hkdfSHA512Data(
        ikm: Data,
        salt: String,
        info: String,
        outputByteCount: Int = 32
    ) -> Data {
        let key = hkdfSHA512(ikm: ikm, salt: salt, info: info, outputByteCount: outputByteCount)
        return key.withUnsafeBytes { Data($0) }
    }

    /// Converts an 8-byte ASCII HAP nonce (e.g. `"PS-Msg05"`) into a 12-byte
    /// ChaCha20-Poly1305 nonce by prepending 4 zero bytes.
    public static func paddedNonce(ascii8: String) throws -> ChaChaPoly.Nonce {
        let utf8 = [UInt8](ascii8.utf8)
        guard utf8.count == 8 else {
            throw AppleTVError.authenticationFailed(message: "Invalid HAP nonce length")
        }
        return try ChaChaPoly.Nonce(data: Data([0, 0, 0, 0] + utf8))
    }

    /// Builds a 12-byte ChaCha20-Poly1305 nonce from a monotonic 64-bit counter
    /// encoded as `[0x00, 0x00, 0x00, 0x00] + littleEndian(counter)`.
    public static func counterNonce(_ counter: UInt64) throws -> ChaChaPoly.Nonce {
        var bytes = [UInt8](repeating: 0, count: 12)
        var le = counter.littleEndian
        withUnsafeBytes(of: &le) { ptr in
            for i in 0..<8 {
                bytes[4 + i] = ptr[i]
            }
        }
        return try ChaChaPoly.Nonce(data: Data(bytes))
    }

    /// Seals plaintext with ChaCha20-Poly1305 and returns `ciphertext || 16-byte tag`.
    public static func chaChaSeal(
        plaintext: Data,
        key: SymmetricKey,
        nonce: ChaChaPoly.Nonce,
        aad: Data = Data()
    ) throws -> Data {
        do {
            let sealed = try ChaChaPoly.seal(plaintext, using: key, nonce: nonce, authenticating: aad)
            var out = Data(capacity: sealed.ciphertext.count + sealed.tag.count)
            out.append(sealed.ciphertext)
            out.append(sealed.tag)
            return out
        } catch {
            throw AppleTVError.authenticationFailed(message: "AEAD seal failed")
        }
    }

    /// Opens `ciphertext || 16-byte tag` with ChaCha20-Poly1305.
    public static func chaChaOpen(
        combined: Data,
        key: SymmetricKey,
        nonce: ChaChaPoly.Nonce,
        aad: Data = Data()
    ) throws -> Data {
        guard combined.count >= 16 else {
            throw AppleTVError.authenticationFailed(message: "AEAD payload shorter than Poly1305 tag")
        }
        let split = combined.index(combined.endIndex, offsetBy: -16)
        let ciphertext = combined[combined.startIndex..<split]
        let tag = combined[split..<combined.endIndex]
        do {
            let box = try ChaChaPoly.SealedBox(nonce: nonce, ciphertext: ciphertext, tag: tag)
            return try ChaChaPoly.open(box, using: key, authenticating: aad)
        } catch {
            throw AppleTVError.authenticationFailed(message: "AEAD verification failed")
        }
    }
}
