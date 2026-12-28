import Foundation
import SwiftProtobuf

/// Lightweight, `SwiftProtobuf`-backed wire definitions for Apple's tunneled
/// Media Remote Protocol (MRP) `NowPlayingInfo` & `SetStateMessage` updates.
/// Defined programmatically so builds never require an external `protoc` compiler.
public enum MRPMessageType: Int, Sendable {
    case unknown = 0
    case setState = 4
    case setArtwork = 5
    case updateContentItem = 56
}

/// Protobuf wire message carrying track metadata inside MRP `SetStateMessage`.
public struct MRPNowPlayingInfo: SwiftProtobuf.Message, Equatable, Sendable {
    public static let protoMessageName = "MRPNowPlayingInfo"

    public var album: String = ""
    public var artist: String = ""
    public var duration: Double = 0
    public var elapsedTime: Double = 0
    public var playbackRate: Float = 0
    public var title: String = ""
    public var artworkData: Data = Data()
    public var artworkMIMEType: String = ""
    public var unknownFields = SwiftProtobuf.UnknownStorage()

    public init() {}

    public mutating func decodeMessage<D: SwiftProtobuf.Decoder>(decoder: inout D) throws {
        while let fieldNumber = try decoder.nextFieldNumber() {
            switch fieldNumber {
            case 1: try decoder.decodeSingularStringField(value: &album)
            case 2: try decoder.decodeSingularStringField(value: &artist)
            case 3: try decoder.decodeSingularDoubleField(value: &duration)
            case 4: try decoder.decodeSingularDoubleField(value: &elapsedTime)
            case 5: try decoder.decodeSingularFloatField(value: &playbackRate)
            case 7: try decoder.decodeSingularStringField(value: &title)
            case 10: try decoder.decodeSingularBytesField(value: &artworkData)
            case 11: try decoder.decodeSingularStringField(value: &artworkMIMEType)
            default: break
            }
        }
    }

    public func traverse<V: SwiftProtobuf.Visitor>(visitor: inout V) throws {
        if !album.isEmpty { try visitor.visitSingularStringField(value: album, fieldNumber: 1) }
        if !artist.isEmpty { try visitor.visitSingularStringField(value: artist, fieldNumber: 2) }
        if duration != 0 { try visitor.visitSingularDoubleField(value: duration, fieldNumber: 3) }
        if elapsedTime != 0 { try visitor.visitSingularDoubleField(value: elapsedTime, fieldNumber: 4) }
        if playbackRate != 0 { try visitor.visitSingularFloatField(value: playbackRate, fieldNumber: 5) }
        if !title.isEmpty { try visitor.visitSingularStringField(value: title, fieldNumber: 7) }
        if !artworkData.isEmpty { try visitor.visitSingularBytesField(value: artworkData, fieldNumber: 10) }
        if !artworkMIMEType.isEmpty { try visitor.visitSingularStringField(value: artworkMIMEType, fieldNumber: 11) }
        try unknownFields.traverse(visitor: &visitor)
    }

    public func isEqualTo(message: any SwiftProtobuf.Message) -> Bool {
        guard let other = message as? Self else { return false }
        return self == other
    }

    public static func == (lhs: MRPNowPlayingInfo, rhs: MRPNowPlayingInfo) -> Bool {
        lhs.album == rhs.album &&
        lhs.artist == rhs.artist &&
        lhs.duration == rhs.duration &&
        lhs.elapsedTime == rhs.elapsedTime &&
        lhs.playbackRate == rhs.playbackRate &&
        lhs.title == rhs.title &&
        lhs.artworkData == rhs.artworkData &&
        lhs.artworkMIMEType == rhs.artworkMIMEType
    }
}

/// Identifies the active media player app on tvOS.
public struct MRPClient: SwiftProtobuf.Message, Equatable, Sendable {
    public static let protoMessageName = "MRPClient"

    public var bundleIdentifier: String = ""
    public var displayName: String = ""
    public var unknownFields = SwiftProtobuf.UnknownStorage()

    public init() {}

    public mutating func decodeMessage<D: SwiftProtobuf.Decoder>(decoder: inout D) throws {
        while let fieldNumber = try decoder.nextFieldNumber() {
            switch fieldNumber {
            case 2: try decoder.decodeSingularStringField(value: &bundleIdentifier)
            case 4: try decoder.decodeSingularStringField(value: &displayName)
            default: break
            }
        }
    }

    public func traverse<V: SwiftProtobuf.Visitor>(visitor: inout V) throws {
        if !bundleIdentifier.isEmpty { try visitor.visitSingularStringField(value: bundleIdentifier, fieldNumber: 2) }
        if !displayName.isEmpty { try visitor.visitSingularStringField(value: displayName, fieldNumber: 4) }
        try unknownFields.traverse(visitor: &visitor)
    }

    public func isEqualTo(message: any SwiftProtobuf.Message) -> Bool {
        guard let other = message as? Self else { return false }
        return self == other
    }

    public static func == (lhs: MRPClient, rhs: MRPClient) -> Bool {
        lhs.bundleIdentifier == rhs.bundleIdentifier &&
        lhs.displayName == rhs.displayName
    }
}

/// MRP `SetStateMessage` payload carrying `NowPlayingInfo`, player identity, and playback state.
public struct MRPSetStateMessage: SwiftProtobuf.Message, Equatable, Sendable {
    public static let protoMessageName = "MRPSetStateMessage"

    public var nowPlayingInfo: MRPNowPlayingInfo?
    public var displayName: String = ""
    public var playbackState: Int32 = 0 // 1=Playing, 2=Paused, 3=Stopped, 5=Loading
    public var client: MRPClient?
    public var unknownFields = SwiftProtobuf.UnknownStorage()

    public init() {}

    public mutating func decodeMessage<D: SwiftProtobuf.Decoder>(decoder: inout D) throws {
        while let fieldNumber = try decoder.nextFieldNumber() {
            switch fieldNumber {
            case 1: try decoder.decodeSingularMessageField(value: &nowPlayingInfo)
            case 4: try decoder.decodeSingularStringField(value: &displayName)
            case 5: try decoder.decodeSingularInt32Field(value: &playbackState)
            case 10: try decoder.decodeSingularMessageField(value: &client)
            default: break
            }
        }
    }

    public func traverse<V: SwiftProtobuf.Visitor>(visitor: inout V) throws {
        if let info = nowPlayingInfo { try visitor.visitSingularMessageField(value: info, fieldNumber: 1) }
        if !displayName.isEmpty { try visitor.visitSingularStringField(value: displayName, fieldNumber: 4) }
        if playbackState != 0 { try visitor.visitSingularInt32Field(value: playbackState, fieldNumber: 5) }
        if let client { try visitor.visitSingularMessageField(value: client, fieldNumber: 10) }
        try unknownFields.traverse(visitor: &visitor)
    }

    public func isEqualTo(message: any SwiftProtobuf.Message) -> Bool {
        guard let other = message as? Self else { return false }
        return self == other
    }

    public static func == (lhs: MRPSetStateMessage, rhs: MRPSetStateMessage) -> Bool {
        lhs.nowPlayingInfo == rhs.nowPlayingInfo &&
        lhs.displayName == rhs.displayName &&
        lhs.playbackState == rhs.playbackState &&
        lhs.client == rhs.client
    }

    /// Maps this MRP message into `AppleTVCore`'s domain `NowPlayingInfo`.
    public func toDomainNowPlaying() -> NowPlayingInfo {
        let state: PlaybackState
        switch playbackState {
        case 1: state = .playing
        case 2: state = .paused
        case 3: state = .stopped
        case 5: state = .loading
        default:
            if let rate = nowPlayingInfo?.playbackRate, rate > 0 {
                state = .playing
            } else {
                state = .idle
            }
        }
        let info = nowPlayingInfo
        let subtitle: String? = {
            guard let info else { return nil }
            if !info.artist.isEmpty && !info.album.isEmpty {
                return "\(info.artist) · \(info.album)"
            }
            if !info.artist.isEmpty { return info.artist }
            if !info.album.isEmpty { return info.album }
            return nil
        }()

        return NowPlayingInfo(
            title: info?.title.isEmpty == false ? info?.title : nil,
            subtitle: subtitle,
            appBundleID: client?.bundleIdentifier.isEmpty == false ? client?.bundleIdentifier : nil,
            appName: client?.displayName.isEmpty == false ? client?.displayName : (displayName.isEmpty ? nil : displayName),
            state: state,
            elapsedSeconds: info.map { $0.elapsedTime },
            durationSeconds: info.flatMap { $0.duration > 0 ? $0.duration : nil },
            artworkData: info?.artworkData.isEmpty == false ? info?.artworkData : nil
        )
    }
}

/// Top-level MRP `ProtocolMessage` envelope.
public struct MRPProtocolMessage: SwiftProtobuf.Message, Equatable, Sendable {
    public static let protoMessageName = "MRPProtocolMessage"

    public var type: Int32 = 0
    public var identifier: String = ""
    public var setStateMessage: MRPSetStateMessage?
    public var unknownFields = SwiftProtobuf.UnknownStorage()

    public init() {}

    public mutating func decodeMessage<D: SwiftProtobuf.Decoder>(decoder: inout D) throws {
        while let fieldNumber = try decoder.nextFieldNumber() {
            switch fieldNumber {
            case 1: try decoder.decodeSingularInt32Field(value: &type)
            case 2: try decoder.decodeSingularStringField(value: &identifier)
            case 9: try decoder.decodeSingularMessageField(value: &setStateMessage)
            default: break
            }
        }
    }

    public func traverse<V: SwiftProtobuf.Visitor>(visitor: inout V) throws {
        if type != 0 { try visitor.visitSingularInt32Field(value: type, fieldNumber: 1) }
        if !identifier.isEmpty { try visitor.visitSingularStringField(value: identifier, fieldNumber: 2) }
        if let setStateMessage { try visitor.visitSingularMessageField(value: setStateMessage, fieldNumber: 9) }
        try unknownFields.traverse(visitor: &visitor)
    }

    public func isEqualTo(message: any SwiftProtobuf.Message) -> Bool {
        guard let other = message as? Self else { return false }
        return self == other
    }

    public static func == (lhs: MRPProtocolMessage, rhs: MRPProtocolMessage) -> Bool {
        lhs.type == rhs.type &&
        lhs.identifier == rhs.identifier &&
        lhs.setStateMessage == rhs.setStateMessage
    }
}

/// Base-128 varint framing used for MRP protobuf packets tunneled over AirPlay 2.
public enum MRPVarintFramer {
    public static func frame(_ message: MRPProtocolMessage) throws -> Data {
        let payload = try message.serializedData()
        return frameRaw(payload)
    }

    public static func frameRaw(_ payload: Data) -> Data {
        var out = Data()
        var value = payload.count
        repeat {
            var byte = UInt8(value & 0x7F)
            value >>= 7
            if value != 0 { byte |= 0x80 }
            out.append(byte)
        } while value != 0
        out.append(payload)
        return out
    }

    /// Decodes as many varint-prefixed protobuf messages as are completely available in `buffer`,
    /// removing consumed bytes from the front.
    public static func drainMessages(from buffer: inout Data) throws -> [MRPProtocolMessage] {
        var messages: [MRPProtocolMessage] = []
        while !buffer.isEmpty {
            let bytes = [UInt8](buffer)
            var length = 0
            var shift = 0
            var headerSize = 0
            var completeVarint = false

            for (idx, byte) in bytes.enumerated() {
                if idx >= 5 {
                    throw AppleTVError.codecError(message: "MRP varint length overflow")
                }
                length |= Int(byte & 0x7F) << shift
                shift += 7
                headerSize = idx + 1
                if (byte & 0x80) == 0 {
                    completeVarint = true
                    break
                }
            }

            guard completeVarint else { break }
            guard buffer.count >= headerSize + length else { break }

            let payloadStart = buffer.index(buffer.startIndex, offsetBy: headerSize)
            let payloadEnd = buffer.index(payloadStart, offsetBy: length)
            let payload = Data(buffer[payloadStart..<payloadEnd])
            buffer.removeSubrange(buffer.startIndex..<payloadEnd)

            let message = try MRPProtocolMessage(serializedBytes: payload)
            messages.append(message)
        }
        return messages
    }
}
