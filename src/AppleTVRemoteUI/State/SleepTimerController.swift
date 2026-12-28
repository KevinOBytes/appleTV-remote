import Foundation

/// Presets for the built-in Apple TV sleep timer.
public enum SleepTimerPreset: Int, CaseIterable, Identifiable, Sendable {
    case off = 0
    case fifteen = 15
    case thirty = 30
    case fortyFive = 45
    case sixty = 60
    case ninety = 90

    public var id: Int { rawValue }

    public var label: String {
        switch self {
        case .off: return "Off"
        default: return "\(rawValue)m"
        }
    }
}

/// Wall-clock-safe sleep timer controller that handles Mac sleep drift accurately.
@MainActor
@Observable
public final class SleepTimerController {
    public private(set) var targetDate: Date?
    public private(set) var remainingSeconds: Int = 0
    public private(set) var selectedPreset: SleepTimerPreset = .off

    private var timerTask: Task<Void, Never>?
    private var onExpire: (@MainActor () -> Void)?

    public init() {}

    public var isActive: Bool {
        targetDate != nil && remainingSeconds > 0
    }

    public var formattedCountdown: String {
        let mins = remainingSeconds / 60
        let secs = remainingSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    public func setPreset(_ preset: SleepTimerPreset, now: Date = Date(), onExpire: @escaping @MainActor () -> Void) {
        self.selectedPreset = preset
        self.onExpire = onExpire
        timerTask?.cancel()
        timerTask = nil

        guard preset != .off else {
            targetDate = nil
            remainingSeconds = 0
            return
        }

        let end = now.addingTimeInterval(TimeInterval(preset.rawValue * 60))
        targetDate = end
        remainingSeconds = preset.rawValue * 60
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { break }
                self?.tick(now: Date())
            }
        }
    }

    public func cancel() {
        selectedPreset = .off
        targetDate = nil
        remainingSeconds = 0
        timerTask?.cancel()
        timerTask = nil
    }

    /// Exposed for deterministic unit testing with injected wall-clock `now`.
    public func tick(now: Date) {
        guard let targetDate else { return }
        let delta = Int(ceil(targetDate.timeIntervalSince(now)))
        if delta <= 0 {
            let callback = onExpire
            cancel()
            callback?()
        } else {
            remainingSeconds = delta
        }
    }
}
