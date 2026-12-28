import Foundation
import Testing
@testable import AppleTVCore

@Suite("Core Codec & Framing Tests")
struct CodecTests {
    @Test("OPACK round-trips primitives, UUID, float, data, arrays, and dictionaries")
    func opackRoundTripAllTypes() throws {
        let uuid = UUID(uuidString: "12345678-1234-5678-1234-567812345678")!
        let largeString = String(repeating: "AppleTV-", count: 40) // >255 bytes
        let largeData = Data((0..<300).map { UInt8($0 & 0xFF) })

        let value: OPACKValue = .dictionary([
            .string("null"): .null,
            .string("true"): .bool(true),
            .string("false"): .bool(false),
            .string("smallInt"): .uint(7),
            .string("byteInt"): .uint(200),
            .string("shortInt"): .uint(40_000),
            .string("wordInt"): .uint(100_000_000),
            .string("qwordInt"): .uint(9_000_000_000),
            .string("float32"): .float32(1.5),
            .string("float64"): .float64(1000.25),
            .string("uuid"): .uuid(uuid),
            .string("shortStr"): .string("_hidC"),
            .string("longStr"): .string(largeString),
            .string("shortData"): .data(Data([0xDE, 0xAD, 0xBE, 0xEF])),
            .string("longData"): .data(largeData),
            .string("list"): .array([.uint(1), .string("_hidC"), .string("_hidC")])
        ])

        let encoded = try OPACKCodec.encode(value)
        let decoded = try OPACKCodec.decode(encoded)
        #expect(decoded == value)
    }

    @Test("OPACK compresses repeated strings via back-references (0xA0..)")
    func opackBackReferences() throws {
        let repeated = "com.apple.TVWatchList"
        let value: OPACKValue = .array(Array(repeating: .string(repeated), count: 8))
        let encoded = try OPACKCodec.encode(value)
        // First occurrence + 7 single-byte back-references must be far smaller than 8 raw copies
        #expect(encoded.count < repeated.utf8.count * 2)
        let decoded = try OPACKCodec.decode(encoded)
        #expect(decoded == value)
    }

    @Test("OPACK encodes and decodes endless collections (>= 15 items)")
    func opackEndlessCollections() throws {
        var dict: [OPACKValue: OPACKValue] = [:]
        var arr: [OPACKValue] = []
        for i in 0..<20 {
            dict[.string("key_\(i)")] = .uint(UInt64(i))
            arr.append(.string("item_\(i)"))
        }
        let dictDecoded = try OPACKCodec.decode(OPACKCodec.encode(.dictionary(dict)))
        #expect(dictDecoded == .dictionary(dict))

        let arrDecoded = try OPACKCodec.decode(OPACKCodec.encode(.array(arr)))
        #expect(arrDecoded == .array(arr))
    }

    @Test("OPACK rejects empty and truncated payloads cleanly")
    func opackMalformedInput() {
        #expect(throws: AppleTVError.self) {
            _ = try OPACKCodec.decode(Data())
        }
        #expect(throws: AppleTVError.self) {
            _ = try OPACKCodec.decode(Data([0x61, 0x10, 0x41])) // string claiming 16 bytes
        }
        #expect(throws: AppleTVError.self) {
            _ = try OPACKCodec.decode(Data([0xA0])) // dangling back-reference
        }
    }

    @Test("TLV8 automatically fragments and reassembles payloads > 255 bytes")
    func tlv8Fragmentation() throws {
        let srpKey = Data((0..<384).map { UInt8($0 & 0xFF) }) // 3072-bit key
        let encoded = TLV8Codec.encode([
            (.state, Data([0x02])),
            (.publicKey, srpKey),
            (.salt, Data([0xAA, 0xBB, 0xCC]))
        ])
        // Must split 384 bytes into 255 + 129 byte chunks
        #expect(encoded.count == (2 + 1) + (2 + 255) + (2 + 129) + (2 + 3))
        let decoded = try TLV8Codec.decodeTags(encoded)
        #expect(decoded[.state] == Data([0x02]))
        #expect(decoded[.publicKey] == srpKey)
        #expect(decoded[.salt] == Data([0xAA, 0xBB, 0xCC]))
    }

    @Test("CompanionFrameDecoder handles split TCP chunks and coalesced packets")
    func frameDecoderStreaming() throws {
        let f1 = CompanionFrame(type: .psStart, payload: Data("hello".utf8))
        let f2 = CompanionFrame(type: .eOpack, payload: Data(repeating: 0xAB, count: 64))
        var stream = try f1.encode()
        stream.append(try f2.encode())

        var decoder = CompanionFrameDecoder()
        // Feed 1 byte at a time to stress partial header & payload boundaries
        var collected: [CompanionFrame] = []
        for byte in stream {
            decoder.append(Data([byte]))
            collected.append(contentsOf: try decoder.drainFrames())
        }
        #expect(collected == [f1, f2])
    }

    @Test("MockTransportChannel pipes bidirectional bytes reliably")
    func mockTransportPipe() async throws {
        let (client, server) = await MockTransportChannel.makePair()
        try await client.connect(host: "127.0.0.1", port: 49152)
        try await client.send(Data("ping".utf8))
        let received = try await server.receive(maxLength: 64)
        #expect(received == Data("ping".utf8))

        try await server.send(Data("pong".utf8))
        let reply = try await client.receive(maxLength: 64)
        #expect(reply == Data("pong".utf8))
        await client.close()
    }
}
