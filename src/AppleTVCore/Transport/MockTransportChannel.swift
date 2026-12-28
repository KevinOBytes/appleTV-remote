import Foundation

/// Deterministic in-memory bidirectional byte pipe for unit and protocol integration tests.
public actor MockTransportChannel: TransportChannel {
    private var peer: MockTransportChannel?
    private var incoming = Data()
    private var waiters: [CheckedContinuation<Data, Error>] = []
    private var isClosed = false
    private(set) public var isConnected = false
    private(set) public var connectedHost: String?
    private(set) public var connectedPort: UInt16?

    public init() {}

    /// Creates a connected client/server pair of mock channels.
    public static func makePair() async -> (client: MockTransportChannel, server: MockTransportChannel) {
        let client = MockTransportChannel()
        let server = MockTransportChannel()
        await client.attach(peer: server)
        await server.attach(peer: client)
        return (client, server)
    }

    private func attach(peer: MockTransportChannel) {
        self.peer = peer
    }

    public func connect(host: String, port: UInt16) async throws {
        guard !isClosed else {
            throw AppleTVError.connectionFailed(message: "Mock transport is closed")
        }
        connectedHost = host
        connectedPort = port
        isConnected = true
    }

    public func send(_ data: Data) async throws {
        guard !isClosed else {
            throw AppleTVError.notConnected
        }
        guard let peer else {
            throw AppleTVError.notConnected
        }
        await peer.enqueue(data)
    }

    public func receive(maxLength: Int) async throws -> Data {
        if !incoming.isEmpty {
            let takeCount = min(maxLength, incoming.count)
            let end = incoming.index(incoming.startIndex, offsetBy: takeCount)
            let chunk = Data(incoming[incoming.startIndex..<end])
            incoming.removeSubrange(incoming.startIndex..<end)
            return chunk
        }
        if isClosed {
            throw AppleTVError.connectionFailed(message: "Mock transport closed")
        }
        return try await withCheckedThrowingContinuation { continuation in
            waiters.append(continuation)
        }
    }

    public func close() async {
        guard !isClosed else { return }
        isClosed = true
        isConnected = false
        let pending = waiters
        waiters.removeAll()
        for waiter in pending {
            waiter.resume(throwing: AppleTVError.connectionFailed(message: "Peer closed mock transport"))
        }
        let other = peer
        peer = nil
        if let other {
            await other.peerClosed()
        }
    }

    private func peerClosed() {
        isClosed = true
        isConnected = false
        let pending = waiters
        waiters.removeAll()
        for waiter in pending {
            waiter.resume(throwing: AppleTVError.connectionFailed(message: "Peer closed mock transport"))
        }
    }

    private func enqueue(_ data: Data) {
        guard !isClosed else { return }
        if !waiters.isEmpty {
            let waiter = waiters.removeFirst()
            waiter.resume(returning: data)
        } else {
            incoming.append(data)
        }
    }
}
