import Foundation

/// Errors emitted by `AppleTVCore` discovery, pairing, transport, and command layers.
public enum AppleTVError: Error, Equatable, Sendable {
    case localNetworkPermissionDenied
    case deviceNotFound(id: String)
    case connectionFailed(message: String)
    case notConnected
    case pairingCancelled
    case invalidPIN
    case authenticationFailed(message: String)
    case codecError(message: String)
    case timeout
    case unsupported(feature: String)
    case keychainError(status: Int32)
}

/// Stored HAP pairing identity for a single Apple TV device (persisted in Keychain).
public struct PairingCredentials: Codable, Equatable, Sendable {
    /// Keychain lookup key matching the discovered `AppleTVDevice.id`.
    public let deviceID: String
    /// Apple TV's own HAP identity string returned in Pair-Setup M6 / verified in Pair-Verify M2.
    public let accessoryID: String
    public let controllerID: String
    public let controllerEd25519PrivateKey: Data
    public let accessoryEd25519PublicKey: Data

    public init(
        deviceID: String,
        accessoryID: String? = nil,
        controllerID: String,
        controllerEd25519PrivateKey: Data,
        accessoryEd25519PublicKey: Data
    ) {
        self.deviceID = deviceID
        self.accessoryID = accessoryID ?? deviceID
        self.controllerID = controllerID
        self.controllerEd25519PrivateKey = controllerEd25519PrivateKey
        self.accessoryEd25519PublicKey = accessoryEd25519PublicKey
    }
}

/// Asynchronous events pushed from an active Apple TV session.
public enum RemoteEvent: Equatable, Sendable {
    case connectionStateChanged(ConnectionState)
    case textInputStarted(TextInputSession)
    case textInputUpdated(TextInputSession)
    case textInputStopped
    case nowPlayingUpdated(NowPlayingInfo)
    case appsUpdated([InstalledApp])
}

/// Abstract bidirectional TCP byte stream allowing deterministic mock testing.
public protocol TransportChannel: Sendable {
    func connect(host: String, port: UInt16) async throws
    func send(_ data: Data) async throws
    func receive(maxLength: Int) async throws -> Data
    func close() async
}

/// Discovers Apple TV devices on the local network.
public protocol DeviceDiscovering: Sendable {
    func discover() async -> AsyncStream<[AppleTVDevice]>
    func stop() async
}

/// Secure persistence interface for pairing credentials (implemented via macOS Keychain).
public protocol CredentialStoring: Sendable {
    func loadCredentials(for deviceID: String) throws -> PairingCredentials?
    func saveCredentials(_ credentials: PairingCredentials) throws
    func deleteCredentials(for deviceID: String) throws
}

/// High-level authenticated session for controlling a connected Apple TV.
public protocol AppleTVSession: Sendable {
    var events: AsyncStream<RemoteEvent> { get }
    func connect(to device: AppleTVDevice) async throws
    func submitPairingPIN(_ pin: String) async throws
    func disconnect() async
    func sendButton(_ command: HidCommand, action: ButtonAction) async throws
    func sendTouch(_ point: TouchPoint) async throws
    func sendMediaControl(_ command: MediaControlCommand, skipSeconds: Double?, volume: Double?) async throws
    func sendText(_ text: String, submit: Bool) async throws
    func clearText() async throws
    func fetchApps() async throws -> [InstalledApp]
    func launchApp(bundleID: String) async throws
}
