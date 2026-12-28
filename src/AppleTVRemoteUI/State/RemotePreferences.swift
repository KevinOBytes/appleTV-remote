import Foundation
import AppKit

/// Trackpad clickpad swipe sensitivity presets.
public enum TrackpadSensitivity: String, CaseIterable, Codable, Sendable, Identifiable {
    case low
    case medium
    case high

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        }
    }

    /// Accumulated scroll delta threshold required to step one D-pad direction.
    public var stepThreshold: CGFloat {
        switch self {
        case .low: return 46
        case .medium: return 30
        case .high: return 18
        }
    }
}

/// Codable rectangle for persisting window bounds separately per mode.
public struct CodableRect: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public init(_ rect: CGRect) {
        self.init(x: rect.origin.x, y: rect.origin.y, width: rect.size.width, height: rect.size.height)
    }

    public var cgRect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }
}

/// Ensures restored window bounds stay inside at least one visible screen frame
/// even after disconnecting an external monitor.
public enum WindowBoundsClamper {
    public static func clamp(_ rect: CGRect, toVisibleScreens screens: [CGRect], fallback: CGRect) -> CGRect {
        guard !screens.isEmpty else { return fallback }
        for screen in screens where screen.intersects(rect) {
            let w = min(rect.width, screen.width)
            let h = min(rect.height, screen.height)
            let x = max(screen.minX, min(rect.minX, screen.maxX - w))
            let y = max(screen.minY, min(rect.minY, screen.maxY - h))
            return CGRect(x: x, y: y, width: w, height: h)
        }
        let primary = screens[0]
        let w = min(fallback.width, primary.width)
        let h = min(fallback.height, primary.height)
        return CGRect(
            x: primary.midX - w / 2,
            y: primary.midY - h / 2,
            width: w,
            height: h
        )
    }
}

/// Manually configured Apple TV entry for VLAN/multicast-blocked networks.
public struct ManualDeviceEntry: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public var name: String
    public var host: String
    public var port: UInt16

    public init(id: String? = nil, name: String, host: String, port: UInt16 = 49152) {
        self.host = host.trimmingCharacters(in: .whitespacesAndNewlines)
        self.port = port
        self.id = id ?? "MANUAL:\(self.host.uppercased()):\(port)"
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.name = cleanName.isEmpty ? self.host : cleanName
    }
}

/// User preferences persisted strictly in `UserDefaults` (never stores pairing secrets).
@MainActor
@Observable
public final class RemotePreferences {
    public static let maxPinnedFavorites = 6

    private enum Keys {
        static let lastDeviceID = "appletv.lastDeviceID"
        static let nicknames = "appletv.nicknames"
        static let pinnedApps = "appletv.pinnedApps"
        static let manualDevices = "appletv.manualDevices"
        static let standardBounds = "appletv.bounds.standard"
        static let deckBounds = "appletv.bounds.deck"
        static let miniBounds = "appletv.bounds.mini"
        static let sensitivity = "appletv.trackpad.sensitivity"
        static let naturalScroll = "appletv.trackpad.naturalScroll"
        static let volumeScroll = "appletv.trackpad.volumeScroll"
        static let hapticsEnabled = "appletv.feedback.haptics"
        static let clickSoundEnabled = "appletv.feedback.clickSound"
        static let hideDockIcon = "appletv.app.hideDockIcon"
        static let liveKeyboardStream = "appletv.rti.liveStream"
        static let optInUpdateCheck = "appletv.updates.optIn"
    }

    private let defaults: UserDefaults

    public var lastUsedDeviceID: String? {
        didSet { defaults.set(lastUsedDeviceID, forKey: Keys.lastDeviceID) }
    }

    public var nicknames: [String: String] {
        didSet { saveCodable(nicknames, key: Keys.nicknames) }
    }

    public var pinnedAppsByDevice: [String: [String]] {
        didSet { saveCodable(pinnedAppsByDevice, key: Keys.pinnedApps) }
    }

    public var manualDevices: [ManualDeviceEntry] {
        didSet { saveCodable(manualDevices, key: Keys.manualDevices) }
    }

    public var standardWindowBounds: CodableRect? {
        didSet { saveCodable(standardWindowBounds, key: Keys.standardBounds) }
    }

    public var deckWindowBounds: CodableRect? {
        didSet { saveCodable(deckWindowBounds, key: Keys.deckBounds) }
    }

    public var miniWindowBounds: CodableRect? {
        didSet { saveCodable(miniWindowBounds, key: Keys.miniBounds) }
    }

    public var trackpadSensitivity: TrackpadSensitivity {
        didSet { defaults.set(trackpadSensitivity.rawValue, forKey: Keys.sensitivity) }
    }

    public var naturalScroll: Bool {
        didSet { defaults.set(naturalScroll, forKey: Keys.naturalScroll) }
    }

    public var scrollForVolume: Bool {
        didSet { defaults.set(scrollForVolume, forKey: Keys.volumeScroll) }
    }

    public var hapticsEnabled: Bool {
        didSet { defaults.set(hapticsEnabled, forKey: Keys.hapticsEnabled) }
    }

    public var clickSoundEnabled: Bool {
        didSet { defaults.set(clickSoundEnabled, forKey: Keys.clickSoundEnabled) }
    }

    public var hideDockIcon: Bool {
        didSet { defaults.set(hideDockIcon, forKey: Keys.hideDockIcon) }
    }

    public var liveKeyboardStream: Bool {
        didSet { defaults.set(liveKeyboardStream, forKey: Keys.liveKeyboardStream) }
    }

    public var optInUpdateCheck: Bool {
        didSet { defaults.set(optInUpdateCheck, forKey: Keys.optInUpdateCheck) }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.lastUsedDeviceID = defaults.string(forKey: Keys.lastDeviceID)
        self.nicknames = Self.loadCodable([String: String].self, key: Keys.nicknames, from: defaults) ?? [:]
        self.pinnedAppsByDevice = Self.loadCodable([String: [String]].self, key: Keys.pinnedApps, from: defaults) ?? [:]
        self.manualDevices = Self.loadCodable([ManualDeviceEntry].self, key: Keys.manualDevices, from: defaults) ?? []
        self.standardWindowBounds = Self.loadCodable(CodableRect.self, key: Keys.standardBounds, from: defaults)
        self.deckWindowBounds = Self.loadCodable(CodableRect.self, key: Keys.deckBounds, from: defaults)
        self.miniWindowBounds = Self.loadCodable(CodableRect.self, key: Keys.miniBounds, from: defaults)
        self.trackpadSensitivity = TrackpadSensitivity(rawValue: defaults.string(forKey: Keys.sensitivity) ?? "") ?? .medium
        self.naturalScroll = defaults.object(forKey: Keys.naturalScroll) as? Bool ?? true
        self.scrollForVolume = defaults.object(forKey: Keys.volumeScroll) as? Bool ?? true
        self.hapticsEnabled = defaults.object(forKey: Keys.hapticsEnabled) as? Bool ?? true
        self.clickSoundEnabled = defaults.object(forKey: Keys.clickSoundEnabled) as? Bool ?? false
        self.hideDockIcon = defaults.object(forKey: Keys.hideDockIcon) as? Bool ?? false
        self.liveKeyboardStream = defaults.object(forKey: Keys.liveKeyboardStream) as? Bool ?? true
        self.optInUpdateCheck = defaults.object(forKey: Keys.optInUpdateCheck) as? Bool ?? false
    }

    public func setNickname(_ nickname: String, for deviceID: String) {
        let trimmed = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            nicknames.removeValue(forKey: deviceID)
        } else {
            nicknames[deviceID] = trimmed
        }
    }

    public func pinnedApps(for deviceID: String) -> [String] {
        pinnedAppsByDevice[deviceID] ?? []
    }

    public func togglePinnedApp(bundleID: String, for deviceID: String) {
        var current = pinnedAppsByDevice[deviceID] ?? []
        if let idx = current.firstIndex(of: bundleID) {
            current.remove(at: idx)
        } else if current.count < Self.maxPinnedFavorites {
            current.append(bundleID)
        }
        pinnedAppsByDevice[deviceID] = current
    }

    public func isPinned(bundleID: String, for deviceID: String) -> Bool {
        pinnedAppsByDevice[deviceID]?.contains(bundleID) ?? false
    }

    public func addManualDevice(_ entry: ManualDeviceEntry) {
        manualDevices.removeAll { $0.id == entry.id }
        manualDevices.append(entry)
    }

    public func removeManualDevice(id: String) {
        manualDevices.removeAll { $0.id == id }
    }

    private func saveCodable<T: Encodable>(_ value: T?, key: String) {
        guard let value else {
            defaults.removeObject(forKey: key)
            return
        }
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }

    private static func loadCodable<T: Decodable>(_ type: T.Type, key: String, from defaults: UserDefaults) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
