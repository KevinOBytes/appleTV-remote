import Foundation

/// Companion Link 4-byte wire frame types (matches `pyatv` `FrameType`).
public enum CompanionFrameType: UInt8, CaseIterable, Equatable, Sendable {
    case unknown = 0
    case noOp = 1
    case psStart = 3
    case psNext = 4
    case pvStart = 5
    case pvNext = 6
    case uOpack = 7
    case eOpack = 8
    case pOpack = 9
    case paReq = 10
    case paRsp = 11
    case sessionStartRequest = 16
    case sessionStartResponse = 17
    case sessionData = 18
    case familyIdentityRequest = 32
    case familyIdentityResponse = 33
    case familyIdentityUpdate = 34
}

/// A framed Companion Link TCP packet: 1-byte type + 24-bit big-endian length + payload.
public struct CompanionFrame: Equatable, Sendable {
    public static let headerLength = 4
    public static let maxPayloadLength = 16 * 1024 * 1024 // 16 MB safety guard

    public let type: CompanionFrameType
    public let payload: Data

    public init(type: CompanionFrameType, payload: Data) {
        self.type = type
        self.payload = payload
    }

    /// Encodes the 4-byte frame header for a given frame type and payload length.
    public static func encodeHeader(type: CompanionFrameType, payloadLength: Int) throws -> Data {
        guard payloadLength >= 0, payloadLength <= 0xFF_FFFF, payloadLength <= maxPayloadLength else {
            throw AppleTVError.codecError(message: "Companion frame payload length out of range: \(payloadLength)")
        }
        let b1 = UInt8((payloadLength >> 16) & 0xFF)
        let b2 = UInt8((payloadLength >> 8) & 0xFF)
        let b3 = UInt8(payloadLength & 0xFF)
        return Data([type.rawValue, b1, b2, b3])
    }

    /// Encodes the full frame (4-byte header + payload).
    public func encode() throws -> Data {
        let header = try Self.encodeHeader(type: type, payloadLength: payload.count)
        var out = Data(capacity: header.count + payload.count)
        out.append(header)
        out.append(payload)
        return out
    }

    /// Decodes a 4-byte header into `(frameType, payloadLength)`.
    public static func decodeHeader(_ header: Data) throws -> (CompanionFrameType, Int) {
        guard header.count == headerLength else {
            throw AppleTVError.codecError(message: "Expected \(headerLength)-byte header, got \(header.count)")
        }
        let bytes = [UInt8](header)
        guard let type = CompanionFrameType(rawValue: bytes[0]) else {
            throw AppleTVError.codecError(message: "Unknown Companion frame type: 0x\(String(bytes[0], radix: 16))")
        }
        let length = (Int(bytes[1]) << 16) | (Int(bytes[2]) << 8) | Int(bytes[3])
        guard length <= maxPayloadLength else {
            throw AppleTVError.codecError(message: "Companion frame exceeds maximum allowed size: \(length)")
        }
        return (type, length)
    }
}

/// Incremental TCP stream decoder that handles split chunks and coalesced frames.
public struct CompanionFrameDecoder: Sendable {
    private var buffer = Data()

    public init() {}

    public mutating func append(_ data: Data) {
        buffer.append(data)
    }

    /// Extracts and returns the next complete frame, or `nil` if more bytes are needed.
    public mutating func nextFrame() throws -> CompanionFrame? {
        guard buffer.count >= CompanionFrame.headerLength else { return nil }

        let headerStart = buffer.startIndex
        let headerEnd = buffer.index(headerStart, offsetBy: CompanionFrame.headerLength)
        let header = Data(buffer[headerStart..<headerEnd])
        let (type, length) = try CompanionFrame.decodeHeader(header)

        let totalNeeded = CompanionFrame.headerLength + length
        guard buffer.count >= totalNeeded else { return nil }

        let payloadEnd = buffer.index(headerEnd, offsetBy: length)
        let payload = Data(buffer[headerEnd..<payloadEnd])
        buffer.removeSubrange(headerStart..<payloadEnd)
        return CompanionFrame(type: type, payload: payload)
    }

    public mutating func drainFrames() throws -> [CompanionFrame] {
        var frames: [CompanionFrame] = []
        while let frame = try nextFrame() {
            frames.append(frame)
        }
        return frames
    }
}
