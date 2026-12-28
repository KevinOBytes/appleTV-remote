import AppKit
import SwiftUI
import AppleTVCore

/// AppKit bridge capturing MacBook two-finger trackpad scroll/swipe phases
/// (filtering momentum flings) and click-and-drag scrubbing over the circular clickpad.
public struct ClickpadTrackpadView: NSViewRepresentable {
    public var sensitivity: TrackpadSensitivity
    public var naturalScroll: Bool
    public var onDirectionStep: (HidCommand) -> Void
    public var onTouchEvent: (TouchPoint) -> Void
    public var onClick: (Bool) -> Void

    public init(
        sensitivity: TrackpadSensitivity,
        naturalScroll: Bool,
        onDirectionStep: @escaping (HidCommand) -> Void,
        onTouchEvent: @escaping (TouchPoint) -> Void,
        onClick: @escaping (Bool) -> Void
    ) {
        self.sensitivity = sensitivity
        self.naturalScroll = naturalScroll
        self.onDirectionStep = onDirectionStep
        self.onTouchEvent = onTouchEvent
        self.onClick = onClick
    }

    public func makeNSView(context: Context) -> TrackpadCaptureNSView {
        let view = TrackpadCaptureNSView()
        update(view)
        return view
    }

    public func updateNSView(_ nsView: TrackpadCaptureNSView, context: Context) {
        update(nsView)
    }

    private func update(_ view: TrackpadCaptureNSView) {
        view.sensitivity = sensitivity
        view.naturalScroll = naturalScroll
        view.onDirectionStep = onDirectionStep
        view.onTouchEvent = onTouchEvent
        view.onClick = onClick
    }
}

@MainActor
public final class TrackpadCaptureNSView: NSView {
    public var sensitivity: TrackpadSensitivity = .medium
    public var naturalScroll: Bool = true
    public var onDirectionStep: ((HidCommand) -> Void)?
    public var onTouchEvent: ((TouchPoint) -> Void)?
    public var onClick: ((Bool) -> Void)?

    private var accumX: CGFloat = 0
    private var accumY: CGFloat = 0
    private var didDrag = false

    public override var acceptsFirstResponder: Bool { false }

    public override func scrollWheel(with event: NSEvent) {
        // Ignore momentum tails so a single MacBook flick maps cleanly to discrete navigation
        guard event.momentumPhase.isEmpty else { return }

        if event.phase == .began {
            accumX = 0
            accumY = 0
        }

        let sign: CGFloat = naturalScroll ? 1.0 : -1.0
        accumX += event.scrollingDeltaX * sign
        accumY += event.scrollingDeltaY * sign

        let threshold = sensitivity.stepThreshold
        if abs(accumX) >= threshold && abs(accumX) >= abs(accumY) {
            onDirectionStep?(accumX > 0 ? .left : .right)
            accumX = 0
            accumY = 0
        } else if abs(accumY) >= threshold && abs(accumY) > abs(accumX) {
            onDirectionStep?(accumY > 0 ? .up : .down)
            accumX = 0
            accumY = 0
        }

        if event.phase == .ended || event.phase == .cancelled {
            accumX = 0
            accumY = 0
        }
    }

    public override func mouseDown(with event: NSEvent) {
        didDrag = false
        let pt = normalizedPoint(from: event)
        onTouchEvent?(TouchPoint(x: pt.x, y: pt.y, phase: .press))
        onClick?(true)
    }

    public override func mouseDragged(with event: NSEvent) {
        didDrag = true
        let pt = normalizedPoint(from: event)
        onTouchEvent?(TouchPoint(x: pt.x, y: pt.y, phase: .hold))
    }

    public override func mouseUp(with event: NSEvent) {
        let pt = normalizedPoint(from: event)
        onTouchEvent?(TouchPoint(x: pt.x, y: pt.y, phase: didDrag ? .release : .click))
        onClick?(false)
    }

    private func normalizedPoint(from event: NSEvent) -> (x: Double, y: Double) {
        let local = convert(event.locationInWindow, from: nil)
        let w = max(bounds.width, 1)
        let h = max(bounds.height, 1)
        let nx = Double(local.x / w)
        let ny = Double(1.0 - (local.y / h)) // top-left origin for tvOS touch surface
        return (min(max(nx, 0), 1), min(max(ny, 0), 1))
    }
}

/// Optional vertical two-finger scroll capture over the Volume rocker (throttled ~130ms).
public struct VolumeScrollCaptureView: NSViewRepresentable {
    public var enabled: Bool
    public var onStep: (HidCommand) -> Void

    public init(enabled: Bool, onStep: @escaping (HidCommand) -> Void) {
        self.enabled = enabled
        self.onStep = onStep
    }

    public func makeNSView(context: Context) -> VolumeScrollNSView {
        let v = VolumeScrollNSView()
        v.enabled = enabled
        v.onStep = onStep
        return v
    }

    public func updateNSView(_ nsView: VolumeScrollNSView, context: Context) {
        nsView.enabled = enabled
        nsView.onStep = onStep
    }
}

@MainActor
public final class VolumeScrollNSView: NSView {
    public var enabled = true
    public var onStep: ((HidCommand) -> Void)?
    private var lastStepTime: TimeInterval = 0

    public override func scrollWheel(with event: NSEvent) {
        guard enabled, event.momentumPhase.isEmpty else {
            super.scrollWheel(with: event)
            return
        }
        let delta = event.scrollingDeltaY
        guard abs(delta) > 2 else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastStepTime >= 0.13 else { return }
        lastStepTime = now
        onStep?(delta > 0 ? .volumeUp : .volumeDown)
    }
}
