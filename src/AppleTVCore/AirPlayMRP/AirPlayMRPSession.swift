import Foundation

/// Optional secondary session actor for AirPlay 2 / tunneled MRP Now Playing metadata.
/// If the AirPlay channel is unavailable or closes, this actor degrades gracefully
/// without interrupting Companion Link remote controls.
public actor AirPlayMRPSession {
    public nonisolated let updates: AsyncStream<NowPlayingInfo>
    private let continuation: AsyncStream<NowPlayingInfo>.Continuation
    private let transportFactory: @Sendable () -> any TransportChannel

    private var channel: (any TransportChannel)?
    private var readTask: Task<Void, Never>?
    private var buffer = Data()

    public init(
        transportFactory: @escaping @Sendable () -> any TransportChannel = { NWTransportChannel() }
    ) {
        self.transportFactory = transportFactory
        var cont: AsyncStream<NowPlayingInfo>.Continuation!
        self.updates = AsyncStream<NowPlayingInfo> { c in
            cont = c
        }
        self.continuation = cont
    }

    /// Starts listening for varint-framed MRP protobuf updates on the AirPlay port.
    /// Safe to fail softly — returns `false` if unavailable instead of crashing the main session.
    @discardableResult
    public func start(host: String, port: UInt16) async -> Bool {
        await stop()
        let chan = transportFactory()
        do {
            try await chan.connect(host: host, port: port)
            channel = chan
            buffer = Data()

            // Send initial RTSP OPTIONS probe with binary plist support
            let probe = try RTSPMessage.encodeRequest(
                method: "OPTIONS",
                uri: "*",
                cseq: 1
            )
            try await chan.send(probe)

            readTask = Task { [weak self] in
                await self?.listenLoop()
            }
            return true
        } catch {
            await chan.close()
            return false
        }
    }

    /// Feeds raw MRP bytes directly (useful for testing tunneled streams).
    public func ingestMRPData(_ data: Data) throws {
        buffer.append(data)
        let messages = try MRPVarintFramer.drainMessages(from: &buffer)
        for msg in messages {
            if let setState = msg.setStateMessage {
                continuation.yield(setState.toDomainNowPlaying())
            }
        }
    }

    public func stop() async {
        readTask?.cancel()
        readTask = nil
        buffer = Data()
        if let chan = channel {
            channel = nil
            await chan.close()
        }
    }

    private func listenLoop() async {
        while !Task.isCancelled {
            guard let chan = channel else { break }
            do {
                let chunk = try await chan.receive(maxLength: 65_536)
                // If an RTSP header arrives first, strip it cleanly; otherwise parse MRP frames
                if let resp = try? RTSPMessage.parseResponse(from: chunk), resp.statusCode == 200 {
                    continue
                }
                try ingestMRPData(chunk)
            } catch {
                break
            }
        }
        await stop()
    }
}
