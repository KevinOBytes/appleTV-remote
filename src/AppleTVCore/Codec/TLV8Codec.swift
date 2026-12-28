import Foundation

/// HomeKit Accessory Protocol (HAP) TLV8 tags used inside Companion `_pd` payloads.
public enum HAPTLVTag: UInt8, CaseIterable, Sendable {
    case method = 0x00
    case identifier = 0x01
    case salt = 0x02
    case publicKey = 0x03
    case proof = 0x04
    case encryptedData = 0x05
    case state = 0x06
    case error = 0x07
    case retryDelay = 0x08
    case certificate = 0x09
    case signature = 0x0A
    case permissions = 0x0B
    case fragmentData = 0x0C
    case fragmentLast = 0x0D
    case name = 0x11
    case flags = 0x13
    case separator = 0xFF
}

/// HAP pairing error codes (`HAPTLVTag.error`).
public enum HAPErrorCode: UInt8, Sendable {
    case unknown = 0x01
    case authentication = 0x02
    case backoff = 0x03
    case maxPeers = 0x04
    case maxTries = 0x05
    case unavailable = 0x06
    case busy = 0x07
}

/// Deterministic HAP TLV8 encoder/decoder with automatic >255-byte fragmentation.
public enum TLV8Codec {
    public static func encode(_ items: [(UInt8, Data)]) -> Data {
        var out = Data()
        for (tag, data) in items {
            if data.isEmpty {
                out.append(tag)
                out.append(0x00)
                continue
            }
            var offset = data.startIndex
            while offset < data.endIndex {
                let remaining = data.distance(from: offset, to: data.endIndex)
                let chunkSize = min(remaining, 255)
                let nextOffset = data.index(offset, offsetBy: chunkSize)
                out.append(tag)
                out.append(UInt8(chunkSize))
                out.append(data[offset..<nextOffset])
                offset = nextOffset
            }
        }
        return out
    }

    public static func encode(_ items: [(HAPTLVTag, Data)]) -> Data {
        encode(items.map { ($0.0.rawValue, $0.1) })
    }

    /// Decodes TLV8 bytes into a tag-keyed dictionary, concatenating consecutive fragmented
    /// chunks sharing the same tag strictly in wire order.
    public static func decode(_ data: Data) throws -> [UInt8: Data] {
        let bytes = [UInt8](data)
        var result: [UInt8: Data] = [:]
        var index = 0
        var lastTag: UInt8?

        while index < bytes.count {
            guard index + 1 < bytes.count else {
                throw AppleTVError.codecError(message: "Truncated TLV8 header at byte \(index)")
            }
            let tag = bytes[index]
            let length = Int(bytes[index + 1])
            index += 2
            guard index + length <= bytes.count else {
                throw AppleTVError.codecError(message: "Truncated TLV8 value for tag 0x\(String(tag, radix: 16))")
            }
            let chunk = Data(bytes[index..<(index + length)])
            index += length

            if tag == HAPTLVTag.separator.rawValue {
                lastTag = nil
                continue
            }

            if lastTag == tag, var existing = result[tag] {
                existing.append(chunk)
                result[tag] = existing
            } else {
                result[tag] = chunk
            }
            lastTag = tag
        }

        return result
    }

    public static func decodeTags(_ data: Data) throws -> [HAPTLVTag: Data] {
        let raw = try decode(data)
        var mapped: [HAPTLVTag: Data] = [:]
        for (k, v) in raw {
            if let tag = HAPTLVTag(rawValue: k) {
                mapped[tag] = v
            }
        }
        return mapped
    }
}
