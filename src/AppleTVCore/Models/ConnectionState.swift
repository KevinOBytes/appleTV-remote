import Foundation

/// Connection lifecycle state exposed to the UI.
public enum ConnectionState: Equatable, Sendable {
    case idle
    case discovering
    case permissionDenied
    case connecting(deviceID: String)
    case pairing(deviceID: String, state: PairingState)
    case connected(deviceID: String)
    case reconnecting(deviceID: String, attempt: Int)
    case disconnected(reason: String?)
}

/// HAP Pair-Setup UI state.
public enum PairingState: Equatable, Sendable {
    case requestingPIN
    case awaitingUserPIN
    case verifyingPIN
    case failed(message: String)
    case succeeded
}

/// Playback status reported by Companion or AirPlay 2 / MRP.
public enum PlaybackState: String, Codable, Equatable, Sendable {
    case idle
    case playing
    case paused
    case loading
    case stopped
}

/// Metadata for currently playing media (populated in Phase 8 via AirPlay 2 / MRP).
public struct NowPlayingInfo: Equatable, Codable, Sendable {
    public var title: String?
    public var subtitle: String?
    public var appBundleID: String?
    public var appName: String?
    public var state: PlaybackState
    public var elapsedSeconds: Double?
    public var durationSeconds: Double?
    public var artworkData: Data?

    public init(
        title: String? = nil,
        subtitle: String? = nil,
        appBundleID: String? = nil,
        appName: String? = nil,
        state: PlaybackState = .idle,
        elapsedSeconds: Double? = nil,
        durationSeconds: Double? = nil,
        artworkData: Data? = nil
    ) {
        self.title = title
        self.subtitle = subtitle
        self.appBundleID = appBundleID
        self.appName = appName
        self.state = state
        self.elapsedSeconds = elapsedSeconds
        self.durationSeconds = durationSeconds
        self.artworkData = artworkData
    }
}

/// Installed tvOS app returned by Companion `_fetchApps`.
public struct InstalledApp: Identifiable, Hashable, Codable, Sendable {
    public var id: String { bundleID }
    public let bundleID: String
    public let name: String

    public init(bundleID: String, name: String) {
        self.bundleID = bundleID
        self.name = name
    }
}

/// Active Remote Text Input (RTI) session metadata from Apple TV (`_tiStarted` / `_tiD`).
public struct TextInputSession: Equatable, Sendable {
    public let prompt: String?
    public let currentText: String
    public let isSecureTextEntry: Bool

    public init(prompt: String? = nil, currentText: String = "", isSecureTextEntry: Bool = false) {
        self.prompt = prompt
        self.currentText = currentText
        self.isSecureTextEntry = isSecureTextEntry
    }
}
