import Foundation

/// Represents an Apple TV discovered on the local network via Bonjour/mDNS
/// (`_companion-link._tcp` and/or `_airplay._tcp`) or added manually.
public struct AppleTVDevice: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public var name: String
    public var nickname: String?
    public var modelIdentifier: String?
    public var host: String
    public var companionPort: UInt16
    public var airPlayPort: UInt16?
    public var osVersion: String?
    public var isPaired: Bool
    public var lastSeen: Date

    /// User-visible display name, preferring a custom nickname when set.
    public var displayName: String {
        let trimmed = nickname?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? name : trimmed
    }

    public init(
        id: String,
        name: String,
        nickname: String? = nil,
        modelIdentifier: String? = nil,
        host: String,
        companionPort: UInt16 = 49152,
        airPlayPort: UInt16? = nil,
        osVersion: String? = nil,
        isPaired: Bool = false,
        lastSeen: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.nickname = nickname
        self.modelIdentifier = modelIdentifier
        self.host = host
        self.companionPort = companionPort
        self.airPlayPort = airPlayPort
        self.osVersion = osVersion
        self.isPaired = isPaired
        self.lastSeen = lastSeen
    }
}
