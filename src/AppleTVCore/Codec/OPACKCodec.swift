import Foundation

/// Swift value representation of Apple's CoreUtils OPACK binary serialization format.
public enum OPACKValue: Sendable, Hashable, Equatable {
    case null
    case bool(Bool)
    case uint(UInt64)
    case int(Int64)
    case float32(Float)
    case float64(Double)
    case string(String)
    case data(Data)
    case uuid(UUID)
    case array([OPACKValue])
    case dictionary([OPACKValue: OPACKValue])

    public var stringValue: String? {
        if case let .string(v) = self { return v }
        return nil
    }

    public var dataValue: Data? {
        if case let .data(v) = self { return v }
        return nil
    }

    public var boolValue: Bool? {
        if case let .bool(v) = self { return v }
        return nil
    }

    public var uint64Value: UInt64? {
        switch self {
        case let .uint(v): return v
        case let .int(v) where v >= 0: return UInt64(v)
        default: return nil
        }
    }

    public var int64Value: Int64? {
        switch self {
        case let .int(v): return v
        case let .uint(v) where v <= UInt64(Int64.max): return Int64(v)
        default: return nil
        }
    }

    public var intValue: Int? {
        int64Value.flatMap { Int(exactly: $0) }
    }

    public var doubleValue: Double? {
        switch self {
        case let .float64(v): return v
        case let .float32(v): return Double(v)
        case let .uint(v): return Double(v)
        case let .int(v): return Double(v)
        default: return nil
        }
    }

    public var arrayValue: [OPACKValue]? {
        if case let .array(v) = self { return v }
        return nil
    }

    public var dictionaryValue: [OPACKValue: OPACKValue]? {
        if case let .dictionary(v) = self { return v }
        return nil
    }

    public subscript(key: String) -> OPACKValue? {
        guard case let .dictionary(dict) = self else { return nil }
        return dict[.string(key)]
    }
}

/// Deterministic OPACK encoder/decoder matching `pyatv/support/opack.py`.
public enum OPACKCodec {
    public static func encode(_ value: OPACKValue) throws -> Data {
        var objectList: [Data] = []
        return try pack(value, objectList: &objectList)
    }

    public static func decode(_ data: Data) throws -> OPACKValue {
        let bytes = [UInt8](data)
        guard !bytes.isEmpty else {
            throw AppleTVError.codecError(message: "Cannot decode empty OPACK buffer")
        }
        var index = 0
        var objectList: [OPACKValue] = []
        let value = try unpack(bytes, index: &index, objectList: &objectList)
        return value
    }

    /// Convenience helper decoding a top-level OPACK dictionary.
    public static func decodeDictionary(_ data: Data) throws -> [OPACKValue: OPACKValue] {
        guard case let .dictionary(dict) = try decode(data) else {
            throw AppleTVError.codecError(message: "Expected top-level OPACK dictionary")
        }
        return dict
    }

    // MARK: - Packing

    private static func pack(_ value: OPACKValue, objectList: inout [Data]) throws -> Data {
        var packed: Data
        switch value {
        case .null:
            packed = Data([0x04])
        case let .bool(flag):
            packed = Data([flag ? 0x01 : 0x02])
        case let .uuid(uuid):
            let u = uuid.uuid
            packed = Data([
                0x05,
                u.0, u.1, u.2, u.3, u.4, u.5, u.6, u.7,
                u.8, u.9, u.10, u.11, u.12, u.13, u.14, u.15
            ])
        case let .uint(v):
            packed = packUInt(v)
        case let .int(v):
            if v >= 0 {
                packed = packUInt(UInt64(v))
            } else {
                // Encode negative signed integers using 8-byte two's complement (matches CoreUtils 0x33)
                packed = packUInt(UInt64(bitPattern: v))
            }
        case let .float32(v):
            var out = Data([0x35])
            appendLE(v.bitPattern, byteCount: 4, to: &out)
            packed = out
        case let .float64(v):
            var out = Data([0x36])
            appendLE(v.bitPattern, byteCount: 8, to: &out)
            packed = out
        case let .string(str):
            let utf8 = Data(str.utf8)
            var out = Data()
            if utf8.count <= 0x20 {
                out.append(UInt8(0x40 + utf8.count))
            } else if utf8.count <= 0xFF {
                out.append(0x61)
                appendLE(UInt64(utf8.count), byteCount: 1, to: &out)
            } else if utf8.count <= 0xFFFF {
                out.append(0x62)
                appendLE(UInt64(utf8.count), byteCount: 2, to: &out)
            } else if utf8.count <= 0xFF_FFFF {
                out.append(0x63)
                appendLE(UInt64(utf8.count), byteCount: 3, to: &out)
            } else {
                out.append(0x64)
                appendLE(UInt64(utf8.count), byteCount: 4, to: &out)
            }
            out.append(utf8)
            packed = out
        case let .data(bytes):
            var out = Data()
            if bytes.count <= 0x20 {
                out.append(UInt8(0x70 + bytes.count))
            } else if bytes.count <= 0xFF {
                out.append(0x91)
                appendLE(UInt64(bytes.count), byteCount: 1, to: &out)
            } else if bytes.count <= 0xFFFF {
                out.append(0x92)
                appendLE(UInt64(bytes.count), byteCount: 2, to: &out)
            } else if bytes.count <= 0xFFFF_FFFF {
                out.append(0x93)
                appendLE(UInt64(bytes.count), byteCount: 4, to: &out)
            } else {
                out.append(0x94)
                appendLE(UInt64(bytes.count), byteCount: 8, to: &out)
            }
            out.append(bytes)
            packed = out
        case let .array(items):
            var out = Data([UInt8(0xD0 + min(items.count, 0x0F))])
            for item in items {
                out.append(try pack(item, objectList: &objectList))
            }
            if items.count >= 0x0F {
                out.append(0x03)
            }
            packed = out
        case let .dictionary(dict):
            var out = Data([UInt8(0xE0 + min(dict.count, 0x0F))])
            // Sort keys deterministically for repeatable tests and wire encoding
            let sorted = dict.sorted { lhs, rhs in
                keySortString(lhs.key) < keySortString(rhs.key)
            }
            for (k, v) in sorted {
                out.append(try pack(k, objectList: &objectList))
                out.append(try pack(v, objectList: &objectList))
            }
            if dict.count >= 0x0F {
                out.append(0x03)
            }
            packed = out
        }

        // Back-reference interning (only for multi-byte non-container primitives matching pyatv)
        let isInternable: Bool
        switch value {
        case .array, .dictionary, .null, .bool:
            isInternable = false
        case .uint(let v):
            isInternable = v >= 0x28
        default:
            isInternable = packed.count > 1
        }

        if isInternable {
            if let existingIndex = objectList.firstIndex(of: packed) {
                if existingIndex < 0x21 {
                    return Data([UInt8(0xA0 + existingIndex)])
                } else if existingIndex <= 0xFF {
                    var ref = Data([0xC1])
                    appendLE(UInt64(existingIndex), byteCount: 1, to: &ref)
                    return ref
                } else if existingIndex <= 0xFFFF {
                    var ref = Data([0xC2])
                    appendLE(UInt64(existingIndex), byteCount: 2, to: &ref)
                    return ref
                } else if existingIndex <= 0xFFFF_FFFF {
                    var ref = Data([0xC3])
                    appendLE(UInt64(existingIndex), byteCount: 4, to: &ref)
                    return ref
                } else {
                    var ref = Data([0xC4])
                    appendLE(UInt64(existingIndex), byteCount: 8, to: &ref)
                    return ref
                }
            } else {
                objectList.append(packed)
            }
        }
        return packed
    }

    private static func packUInt(_ value: UInt64) -> Data {
        if value < 0x28 {
            return Data([UInt8(value + 8)])
        } else if value <= 0xFF {
            var out = Data([0x30])
            appendLE(value, byteCount: 1, to: &out)
            return out
        } else if value <= 0xFFFF {
            var out = Data([0x31])
            appendLE(value, byteCount: 2, to: &out)
            return out
        } else if value <= 0xFFFF_FFFF {
            var out = Data([0x32])
            appendLE(value, byteCount: 4, to: &out)
            return out
        } else {
            var out = Data([0x33])
            appendLE(value, byteCount: 8, to: &out)
            return out
        }
    }

    private static func keySortString(_ key: OPACKValue) -> String {
        switch key {
        case let .string(s): return "0:\(s)"
        case let .uint(u): return "1:\(String(format: "%020llu", u))"
        case let .int(i): return "2:\(i)"
        default: return "9:\(String(describing: key))"
        }
    }

    // MARK: - Unpacking

    private static func unpack(_ bytes: [UInt8], index: inout Int, objectList: inout [OPACKValue]) throws -> OPACKValue {
        guard index < bytes.count else {
            throw AppleTVError.codecError(message: "Unexpected end of OPACK stream")
        }
        let tag = bytes[index]
        index += 1

        var value: OPACKValue
        var addToObjectList = true

        switch tag {
        case 0x01:
            value = .bool(true)
            addToObjectList = false
        case 0x02:
            value = .bool(false)
            addToObjectList = false
        case 0x04:
            value = .null
            addToObjectList = false
        case 0x05:
            let slice = Array(try take(bytes, index: &index, count: 16))
            let tuple: uuid_t = (
                slice[0], slice[1], slice[2], slice[3],
                slice[4], slice[5], slice[6], slice[7],
                slice[8], slice[9], slice[10], slice[11],
                slice[12], slice[13], slice[14], slice[15]
            )
            value = .uuid(UUID(uuid: tuple))
        case 0x06:
            // Absolute time (8-byte LE integer fallback matching pyatv)
            let slice = try take(bytes, index: &index, count: 8)
            value = .uint(readLE(slice))
        case 0x08...0x2F:
            value = .uint(UInt64(tag - 8))
            addToObjectList = false
        case 0x35:
            let slice = try take(bytes, index: &index, count: 4)
            value = .float32(Float(bitPattern: UInt32(readLE(slice))))
        case 0x36:
            let slice = try take(bytes, index: &index, count: 8)
            value = .float64(Double(bitPattern: readLE(slice)))
        case 0x30...0x33:
            let byteCount = 1 << Int(tag & 0x0F)
            let slice = try take(bytes, index: &index, count: byteCount)
            value = .uint(readLE(slice))
        case 0x40...0x60:
            let length = Int(tag - 0x40)
            let slice = try take(bytes, index: &index, count: length)
            guard let string = String(bytes: slice, encoding: .utf8) else {
                throw AppleTVError.codecError(message: "Invalid UTF-8 string in OPACK")
            }
            value = .string(string)
        case 0x61...0x64:
            let lenBytesCount = Int(tag & 0x0F)
            let lenSlice = try take(bytes, index: &index, count: lenBytesCount)
            let length = Int(readLE(lenSlice))
            let slice = try take(bytes, index: &index, count: length)
            guard let string = String(bytes: slice, encoding: .utf8) else {
                throw AppleTVError.codecError(message: "Invalid UTF-8 extended string in OPACK")
            }
            value = .string(string)
        case 0x70...0x90:
            let length = Int(tag - 0x70)
            let slice = try take(bytes, index: &index, count: length)
            value = .data(Data(slice))
        case 0x91...0x94:
            let lenBytesCount = 1 << (Int(tag & 0x0F) - 1)
            let lenSlice = try take(bytes, index: &index, count: lenBytesCount)
            let length = Int(readLE(lenSlice))
            let slice = try take(bytes, index: &index, count: length)
            value = .data(Data(slice))
        case 0xA0...0xC0:
            let refIndex = Int(tag - 0xA0)
            guard refIndex < objectList.count else {
                throw AppleTVError.codecError(message: "Invalid OPACK back-reference index: \(refIndex)")
            }
            value = objectList[refIndex]
            addToObjectList = false
        case 0xC1...0xC4:
            let idxByteCount = Int(tag - 0xC0)
            let idxSlice = try take(bytes, index: &index, count: idxByteCount)
            let refIndex = Int(readLE(idxSlice))
            guard refIndex < objectList.count else {
                throw AppleTVError.codecError(message: "Invalid extended OPACK back-reference index: \(refIndex)")
            }
            value = objectList[refIndex]
            addToObjectList = false
        case 0xD0...0xDF:
            let count = Int(tag & 0x0F)
            var array: [OPACKValue] = []
            if count == 0x0F {
                while true {
                    guard index < bytes.count else {
                        throw AppleTVError.codecError(message: "Unterminated OPACK array")
                    }
                    if bytes[index] == 0x03 {
                        index += 1
                        break
                    }
                    array.append(try unpack(bytes, index: &index, objectList: &objectList))
                }
            } else {
                array.reserveCapacity(count)
                for _ in 0..<count {
                    array.append(try unpack(bytes, index: &index, objectList: &objectList))
                }
            }
            value = .array(array)
            addToObjectList = false
        case 0xE0...0xEF:
            let count = Int(tag & 0x0F)
            var dict: [OPACKValue: OPACKValue] = [:]
            if count == 0x0F {
                while true {
                    guard index < bytes.count else {
                        throw AppleTVError.codecError(message: "Unterminated OPACK dictionary")
                    }
                    if bytes[index] == 0x03 {
                        index += 1
                        break
                    }
                    let key = try unpack(bytes, index: &index, objectList: &objectList)
                    let val = try unpack(bytes, index: &index, objectList: &objectList)
                    dict[key] = val
                }
            } else {
                dict.reserveCapacity(count)
                for _ in 0..<count {
                    let key = try unpack(bytes, index: &index, objectList: &objectList)
                    let val = try unpack(bytes, index: &index, objectList: &objectList)
                    dict[key] = val
                }
            }
            value = .dictionary(dict)
            addToObjectList = false
        default:
            throw AppleTVError.codecError(message: "Unsupported OPACK tag: 0x\(String(tag, radix: 16))")
        }

        if addToObjectList && !objectList.contains(value) {
            objectList.append(value)
        }
        return value
    }

    // MARK: - Byte Helpers

    private static func appendLE(_ value: UInt64, byteCount: Int, to data: inout Data) {
        for shift in 0..<byteCount {
            data.append(UInt8((value >> (shift * 8)) & 0xFF))
        }
    }

    private static func appendLE(_ value: UInt32, byteCount: Int, to data: inout Data) {
        appendLE(UInt64(value), byteCount: byteCount, to: &data)
    }

    private static func readLE(_ bytes: ArraySlice<UInt8>) -> UInt64 {
        var result: UInt64 = 0
        for (i, byte) in bytes.enumerated() {
            result |= UInt64(byte) << (i * 8)
        }
        return result
    }

    private static func take(_ bytes: [UInt8], index: inout Int, count: Int) throws -> ArraySlice<UInt8> {
        guard count >= 0, index <= bytes.count - count else {
            throw AppleTVError.codecError(message: "Truncated OPACK payload (need \(count) bytes)")
        }
        let slice = bytes[index..<(index + count)]
        index += count
        return slice
    }
}
