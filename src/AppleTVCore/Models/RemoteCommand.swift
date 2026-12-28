import Foundation

/// Companion Link discrete HID button codes (`_hidC` / `_hidC`).
public enum HidCommand: UInt32, CaseIterable, Codable, Sendable {
    case up = 1
    case down = 2
    case left = 3
    case right = 4
    case menu = 5
    case select = 6
    case home = 7
    case volumeUp = 8
    case volumeDown = 9
    case siri = 10
    case screensaver = 11
    case sleep = 12
    case wake = 13
    case playPause = 14
    case channelUp = 15
    case channelDown = 16
    case guide = 17
    case pageUp = 18
    case pageDown = 19
}

/// Companion Link HID button action (`_hBtS`).
public enum ButtonAction: UInt32, Codable, Sendable {
    case press = 1
    case release = 2
}

/// Companion Link media control command codes (`_mcc`).
public enum MediaControlCommand: UInt32, CaseIterable, Codable, Sendable {
    case play = 1
    case pause = 2
    case nextTrack = 3
    case previousTrack = 4
    case getVolume = 5
    case setVolume = 6
    case skipBy = 7
    case fastForwardBegin = 8
    case fastForwardEnd = 9
    case rewindBegin = 10
    case rewindEnd = 11
    case getCaptionSettings = 12
    case setCaptionSettings = 13
}

/// Phase for continuous clickpad touch events (`_hidT` / `_tPh`).
/// Values match Apple Companion Link / `pyatv` `TouchAction`.
public enum TouchPhase: UInt32, Codable, Sendable {
    case press = 1
    case hold = 3
    case release = 4
    case click = 5
}

/// Normalized clickpad touch coordinate (`0.0...1.0`) for `_hidT` streaming.
/// Converted to integer `0...1000` on the wire.
public struct TouchPoint: Equatable, Codable, Sendable {
    public let x: Double
    public let y: Double
    public let phase: TouchPhase

    public init(x: Double, y: Double, phase: TouchPhase) {
        self.x = min(max(x, 0.0), 1.0)
        self.y = min(max(y, 0.0), 1.0)
        self.phase = phase
    }
}

/// Apple TV attention / power state reported by `FetchAttentionState`.
public enum SystemStatus: UInt8, Codable, Equatable, Sendable {
    case unknown = 0
    case asleep = 1
    case screensaver = 2
    case awake = 3
    case idle = 4
}
