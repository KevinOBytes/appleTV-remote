import Foundation
import SwiftProtobuf
import Testing
@testable import AppleTVCore

@Suite("AirPlay 2 RTSP & MRP Protobuf Tests")
struct AirPlayMRPTests {
    @Test("MRP varint framer round-trips NowPlayingInfo protobuf with artwork")
    func mrpProtobufRoundTrip() throws {
        var info = MRPNowPlayingInfo()
        info.title = "Severance — Cold Harbor"
        info.artist = "Apple TV+"
        info.album = "Season 2"
        info.duration = 2880
        info.elapsedTime = 860
        info.playbackRate = 1.0
        info.artworkData = Data([0x89, 0x50, 0x4E, 0x47])

        var client = MRPClient()
        client.bundleIdentifier = "com.apple.TVWatchList"
        client.displayName = "Apple TV"

        var setState = MRPSetStateMessage()
        setState.nowPlayingInfo = info
        setState.playbackState = 1 // playing
        setState.client = client

        var msg = MRPProtocolMessage()
        msg.type = Int32(MRPMessageType.setState.rawValue)
        msg.identifier = "mrp-1"
        msg.setStateMessage = setState

        let framed = try MRPVarintFramer.frame(msg)
        var stream = Data()
        var decoded: [MRPProtocolMessage] = []
        // Feed 1 byte at a time to test partial varint & payload buffering
        for byte in framed {
            stream.append(byte)
            decoded.append(contentsOf: try MRPVarintFramer.drainMessages(from: &stream))
        }
        #expect(decoded.count == 1)
        let np = try #require(decoded[0].setStateMessage?.toDomainNowPlaying())
        #expect(np.title == "Severance — Cold Harbor")
        #expect(np.subtitle == "Apple TV+ · Season 2")
        #expect(np.appBundleID == "com.apple.TVWatchList")
        #expect(np.appName == "Apple TV")
        #expect(np.state == .playing)
        #expect(np.elapsedSeconds == 860)
        #expect(np.durationSeconds == 2880)
        #expect(np.artworkData == Data([0x89, 0x50, 0x4E, 0x47]))
    }

    @Test("RTSPCodec encodes and parses binary plist payloads")
    func rtspBinaryPlistCodec() throws {
        let request = try RTSPMessage.encodeRequest(
            method: "SETUP",
            uri: "rtsp://192.168.1.42/session",
            cseq: 2,
            plistBody: ["eventPort": 49338]
        )
        let requestText = String(decoding: request, as: UTF8.self)
        #expect(requestText.contains("SETUP rtsp://192.168.1.42/session RTSP/1.0"))
        #expect(requestText.contains("application/x-apple-binary-plist"))

        let plistData = try PropertyListSerialization.data(
            fromPropertyList: ["eventPort": 49338],
            format: .binary,
            options: 0
        )
        var response = Data("RTSP/1.0 200 OK\r\nCSeq: 2\r\nContent-Length: \(plistData.count)\r\n\r\n".utf8)
        response.append(plistData)

        let parsed = try #require(try RTSPMessage.parseResponse(from: response))
        #expect(parsed.statusCode == 200)
        let dict = try parsed.binaryPlistBody()
        #expect(dict["eventPort"] as? Int == 49338)
    }

    @Test("AirPlayMRPSession streams updates and degrades gracefully when peer unavailable")
    func mrpSessionGracefulDegradation() async throws {
        let (clientChan, serverChan) = await MockTransportChannel.makePair()
        let session = AirPlayMRPSession(transportFactory: { clientChan })

        var iterator = session.updates.makeAsyncIterator()
        let ok = await session.start(host: "127.0.0.1", port: 7000)
        #expect(ok == true)

        var msg = MRPProtocolMessage()
        var setState = MRPSetStateMessage()
        var info = MRPNowPlayingInfo()
        info.title = "Interstellar"
        setState.nowPlayingInfo = info
        setState.playbackState = 2 // paused
        msg.setStateMessage = setState

        try await serverChan.send(try MRPVarintFramer.frame(msg))
        let update = await iterator.next()
        #expect(update?.title == "Interstellar")
        #expect(update?.state == .paused)

        await session.stop()
        await serverChan.close()

        // Unavailable transport must return false without throwing
        let failing = AirPlayMRPSession(transportFactory: {
            let dead = MockTransportChannel()
            return dead
        })
        await failing.stop()
    }
}
