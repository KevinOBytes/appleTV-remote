import Foundation
import Network

/// `Network.framework` TCP implementation of `TransportChannel`.
public actor NWTransportChannel: TransportChannel {
    private var connection: NWConnection?
    private let queue = DispatchQueue(label: "com.tkoresearch.appletv-remote.transport")

    public init() {}

    public func connect(host: String, port: UInt16) async throws {
        await close()

        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw AppleTVError.connectionFailed(message: "Invalid port: \(port)")
        }
        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(host), port: nwPort)
        let params = NWParameters.tcp
        if let tcp = params.defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options {
            tcp.noDelay = true
            tcp.connectionTimeout = 8
        }
        let conn = NWConnection(to: endpoint, using: params)
        connection = conn

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let resumed = LockedFlag()
            conn.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if resumed.trySet() {
                        continuation.resume()
                    }
                case let .failed(error):
                    if resumed.trySet() {
                        continuation.resume(throwing: Self.mapError(error))
                    }
                case .cancelled:
                    if resumed.trySet() {
                        continuation.resume(throwing: AppleTVError.connectionFailed(message: "Connection cancelled"))
                    }
                case let .waiting(error):
                    if case let .dns(dnsError) = error, dnsError == -65570 {
                        if resumed.trySet() {
                            continuation.resume(throwing: AppleTVError.localNetworkPermissionDenied)
                        }
                    }
                default:
                    break
                }
            }
            conn.start(queue: queue)
        }
    }

    public func send(_ data: Data) async throws {
        guard let conn = connection else { throw AppleTVError.notConnected }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            conn.send(content: data, completion: .contentProcessed { error in
                if let error {
                    continuation.resume(throwing: Self.mapError(error))
                } else {
                    continuation.resume()
                }
            })
        }
    }

    public func receive(maxLength: Int) async throws -> Data {
        guard let conn = connection else { throw AppleTVError.notConnected }
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
            conn.receive(minimumIncompleteLength: 1, maximumLength: maxLength) { content, _, isComplete, error in
                if let error {
                    continuation.resume(throwing: Self.mapError(error))
                } else if let content, !content.isEmpty {
                    continuation.resume(returning: content)
                } else if isComplete {
                    continuation.resume(throwing: AppleTVError.connectionFailed(message: "Peer closed connection"))
                } else {
                    continuation.resume(returning: Data())
                }
            }
        }
    }

    public func close() async {
        connection?.stateUpdateHandler = nil
        connection?.cancel()
        connection = nil
    }

    private static func mapError(_ error: NWError) -> AppleTVError {
        if case let .dns(code) = error, code == -65570 {
            return .localNetworkPermissionDenied
        }
        return .connectionFailed(message: error.localizedDescription)
    }
}

/// Thread-safe one-shot guard for `NWConnection` state callbacks.
private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var isSet = false

    func trySet() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if isSet { return false }
        isSet = true
        return true
    }
}
