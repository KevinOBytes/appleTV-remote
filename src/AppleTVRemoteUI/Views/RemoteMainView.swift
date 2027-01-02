import AppKit
import SwiftUI
import AppleTVCore

/// Full Siri Remote–inspired main interface (`320×660 pt` compact / `660×660 pt` expanded deck).
public struct RemoteMainView: View {
    @Bindable var store: RemoteSessionStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.openSettings) private var openSettings
    @State private var eventMonitor: Any?

    public init(store: RemoteSessionStore) {
        self.store = store
    }

    private var chassisColor: Color {
        colorScheme == .dark ? RemoteTheme.chassisDark : RemoteTheme.chassisLight
    }

    private var buttonSurface: Color {
        colorScheme == .dark ? RemoteTheme.surfaceDark : RemoteTheme.surfaceLight
    }

    private var primaryInk: Color {
        colorScheme == .dark ? RemoteTheme.primaryInkDark : RemoteTheme.primaryInkLight
    }

    private var accentColor: Color {
        colorScheme == .dark ? RemoteTheme.accentIceDark : RemoteTheme.accentIceLight
    }

    private var rimStroke: Color {
        colorScheme == .dark ? Color.white.opacity(0.09) : Color.black.opacity(0.10)
    }

    private var statusColor: Color {
        switch store.connectionState {
        case .connected: return RemoteTheme.statusConnected
        case .discovering, .connecting, .pairing, .reconnecting: return RemoteTheme.statusPairing
        case .permissionDenied, .disconnected: return RemoteTheme.statusOffline
        case .idle: return .secondary
        }
    }

    public var body: some View {
        HStack(spacing: 0) {
            remoteChassis
                .frame(width: RemoteTheme.standardWidth, height: RemoteTheme.standardHeight)

            if store.isDeckExpanded {
                Divider()
                    .overlay(rimStroke)
                CompanionDrawerView(store: store)
                    .frame(height: RemoteTheme.standardHeight)
                    .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
            }
        }
        .background {
            if reduceTransparency {
                chassisColor
            } else {
                chassisColor.opacity(0.92).background(.ultraThinMaterial)
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.1) : RemoteTheme.drawerSpring, value: store.isDeckExpanded)
        .sheet(isPresented: $store.showPairingSheet) {
            PairingSheetView(store: store)
        }
        .sheet(isPresented: $store.showManualConnectSheet) {
            ManualConnectSheetView(store: store)
        }
        .sheet(isPresented: $store.showCheatSheet) {
            KeyboardShortcutsSheetView()
        }
        .onAppear {
            store.startDiscovery()
            installKeyboardMonitor()
        }
        .onDisappear {
            store.endHoldButton()
            removeKeyboardMonitor()
        }
    }

    // MARK: - Remote Chassis

    private var remoteChassis: some View {
        VStack(spacing: 20) {
            headerBar

            if store.permissionDenied {
                permissionBanner
            }

            clickpad

            primaryCluster

            Spacer(minLength: 0)

            utilityStrip
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            Menu {
                if store.allDevices.isEmpty {
                    Text("Searching for Apple TVs on your Wi-Fi…")
                } else {
                    ForEach(store.allDevices) { device in
                        Button {
                            store.connect(to: device)
                        } label: {
                            HStack {
                                Text(device.displayName)
                                if device.id == store.selectedDevice?.id {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
                Divider()
                Button("Rescan Network", systemImage: "arrow.clockwise") {
                    store.rescan()
                }
                Button("Add by IP Address…", systemImage: "plus.circle") {
                    store.showManualConnectSheet = true
                }
            } label: {
                HStack(spacing: 7) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 8, height: 8)
                    Text(store.selectedDevice?.displayName ?? "Find Apple TV")
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .foregroundStyle(primaryInk)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(buttonSurface, in: Capsule())
                .overlay(Capsule().stroke(rimStroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Active Apple TV: \(store.selectedDevice?.displayName ?? "None"). \(store.statusLabel)")

            Spacer(minLength: 4)

            if store.sleepTimer.isActive {
                Text(store.sleepTimer.formattedCountdown)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(accentColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(accentColor.opacity(0.14), in: Capsule())
            }

            Button {
                store.isDeckExpanded.toggle()
            } label: {
                Image(systemName: store.isDeckExpanded ? "sidebar.right" : "rectangle.split.2x1")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(store.isDeckExpanded ? accentColor : .secondary)
                    .frame(width: 28, height: 28)
                    .background(buttonSurface, in: Circle())
                    .overlay(Circle().stroke(rimStroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Toggle Companion Deck (⌘⇧D)")
            .accessibilityLabel("Toggle Companion Deck")

            Button {
                store.isMiniModeVisible.toggle()
            } label: {
                Image(systemName: "pip")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(store.isMiniModeVisible ? accentColor : .secondary)
                    .frame(width: 28, height: 28)
                    .background(buttonSurface, in: Circle())
                    .overlay(Circle().stroke(rimStroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Toggle Floating Mini Remote (⌘⇧M)")
            .accessibilityLabel("Toggle Floating Mini Remote")
        }
    }

    private var permissionBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Allow Local Network access in System Settings so AppleTV Remote can find your Apple TV.")
                .font(.caption)
                .foregroundStyle(primaryInk)
            HStack {
                Button("Open Settings") {
                    store.openLocalNetworkSettings()
                }
                .controlSize(.small)
                .buttonStyle(.borderedProminent)
                Button("Retry") {
                    store.rescan()
                }
                .controlSize(.small)
            }
        }
        .padding(10)
        .background(RemoteTheme.statusOffline.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(RemoteTheme.statusOffline.opacity(0.35), lineWidth: 1))
    }

    // MARK: - Circular Touch Clickpad

    private var clickpad: some View {
        ZStack {
            Circle()
                .fill(buttonSurface)
                .frame(width: RemoteTheme.clickpadSize, height: RemoteTheme.clickpadSize)
                .overlay(Circle().stroke(rimStroke, lineWidth: 1))
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.42 : 0.09), radius: 14, y: 6)

            // Native MacBook trackpad two-finger swipe & drag capture
            ClickpadTrackpadView(
                sensitivity: store.preferences.trackpadSensitivity,
                naturalScroll: store.preferences.naturalScroll,
                onDirectionStep: { store.tapButton($0) },
                onTouchEvent: { store.sendTouch($0) },
                onClick: { _ in }
            )
            .frame(width: RemoteTheme.clickpadSize, height: RemoteTheme.clickpadSize)
            .clipShape(Circle())

            VStack {
                directionButton(icon: "chevron.up", label: "Navigate Up", command: .up)
                Spacer()
                directionButton(icon: "chevron.down", label: "Navigate Down", command: .down)
            }
            .frame(height: RemoteTheme.clickpadSize - 16)

            HStack {
                directionButton(icon: "chevron.left", label: "Navigate Left", command: .left)
                Spacer()
                directionButton(icon: "chevron.right", label: "Navigate Right", command: .right)
            }
            .frame(width: RemoteTheme.clickpadSize - 16)

            HoldableCircleButton(
                size: RemoteTheme.selectWellSize,
                fill: colorScheme == .dark ? RemoteTheme.clickpadCenterDark : RemoteTheme.chassisLight,
                stroke: store.lastRippleDirection == .select ? accentColor : rimStroke,
                reduceMotion: reduceMotion,
                accessibilityLabel: "Select",
                accessibilityHint: "Activates the highlighted item. Hold for options.",
                onPress: { store.beginHoldButton(.select, repeatable: false) },
                onRelease: { store.endHoldButton() }
            ) {
                Circle()
                    .fill(store.lastRippleDirection == .select ? accentColor.opacity(0.22) : Color.clear)
                    .frame(width: RemoteTheme.selectWellSize - 10, height: RemoteTheme.selectWellSize - 10)
            }
        }
    }

    private func directionButton(icon: String, label: String, command: HidCommand) -> some View {
        HoldableIconButton(
            systemImage: icon,
            tint: store.lastRippleDirection == command ? accentColor : .secondary,
            accessibilityLabel: label,
            onPress: { store.beginHoldButton(command, repeatable: true) },
            onRelease: { store.endHoldButton() }
        )
    }

    // MARK: - 2x3 Primary Control Cluster

    private var primaryCluster: some View {
        HStack(spacing: 22) {
            VStack(spacing: 16) {
                roundControlButton(icon: "chevron.left", label: "Back", hint: "Hold to return Home", command: .menu)
                roundControlButton(icon: "mic.fill", label: "Siri", hint: "Opens Siri or Search on Apple TV", command: .siri)
                roundControlButton(icon: "playpause.fill", label: "Play or Pause", hint: "Toggles playback", command: .playPause)
            }

            VStack(spacing: 16) {
                roundControlButton(icon: "tv", label: "TV and Home", hint: "Hold to open Control Center", command: .home)

                // Volume capsule with optional trackpad scroll stepping
                ZStack {
                    VolumeScrollCaptureView(enabled: store.preferences.scrollForVolume) { step in
                        store.sendVolumeStep(step)
                    }
                    .frame(width: RemoteTheme.primaryButtonSize, height: 120)

                    VStack(spacing: 0) {
                        HoldableIconButton(
                            systemImage: "plus",
                            tint: primaryInk,
                            size: CGSize(width: RemoteTheme.primaryButtonSize, height: 60),
                            iconSize: 17,
                            accessibilityLabel: "Volume Up",
                            onPress: { store.beginHoldButton(.volumeUp, repeatable: true) },
                            onRelease: { store.endHoldButton() }
                        )

                        Divider()
                            .frame(width: 28)
                            .overlay(rimStroke)

                        HoldableIconButton(
                            systemImage: "minus",
                            tint: primaryInk,
                            size: CGSize(width: RemoteTheme.primaryButtonSize, height: 60),
                            iconSize: 17,
                            accessibilityLabel: "Volume Down",
                            onPress: { store.beginHoldButton(.volumeDown, repeatable: true) },
                            onRelease: { store.endHoldButton() }
                        )
                    }
                }
                .background(buttonSurface, in: Capsule())
                .overlay(Capsule().stroke(rimStroke, lineWidth: 1))
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.06), radius: 8, y: 4)
            }
        }
    }

    private func roundControlButton(icon: String, label: String, hint: String, command: HidCommand) -> some View {
        HoldableCircleButton(
            size: RemoteTheme.primaryButtonSize,
            fill: buttonSurface,
            stroke: rimStroke,
            reduceMotion: reduceMotion,
            accessibilityLabel: label,
            accessibilityHint: hint,
            onPress: { store.beginHoldButton(command, repeatable: false) },
            onRelease: { store.endHoldButton() }
        ) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(primaryInk)
        }
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.06), radius: 8, y: 4)
    }

    // MARK: - Bottom Utility Strip

    private var utilityStrip: some View {
        HStack(spacing: 8) {
            Button {
                store.togglePower()
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(store.systemStatus == .asleep ? RemoteTheme.statusOffline : .secondary)
                    .frame(width: 30, height: 30)
                    .background(buttonSurface, in: Circle())
                    .overlay(Circle().stroke(rimStroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help(store.systemStatus == .asleep ? "Wake Apple TV" : "Sleep Apple TV")
            .accessibilityLabel(store.systemStatus == .asleep ? "Wake Apple TV" : "Sleep Apple TV")

            Button {
                store.toggleMute()
            } label: {
                Image(systemName: "speaker.slash.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
                    .background(buttonSurface, in: Circle())
                    .overlay(Circle().stroke(rimStroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Mute (M)")
            .accessibilityLabel("Mute")

            Spacer(minLength: 4)

            Button {
                store.isDeckExpanded = true
                store.focusRTIKeyboardRequestCount += 1
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 11))
                    Text(store.activeTextInput != nil ? "Type" : store.statusLabel)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(store.activeTextInput != nil ? accentColor : .secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(buttonSurface, in: Capsule())
                .overlay(Capsule().stroke(store.activeTextInput != nil ? accentColor.opacity(0.6) : rimStroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open TV Keyboard")

            Spacer(minLength: 4)

            Button {
                store.showCheatSheet = true
            } label: {
                Image(systemName: "questionmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .background(buttonSurface, in: Circle())
                    .overlay(Circle().stroke(rimStroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Keyboard Shortcuts (?)")
            .accessibilityLabel("Keyboard Shortcuts")

            Button {
                openSettings()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .background(buttonSurface, in: Circle())
                    .overlay(Circle().stroke(rimStroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Settings (⌘,)")
            .accessibilityLabel("Settings")
        }
    }

    // MARK: - Keyboard Event Monitor

    private func installKeyboardMonitor() {
        removeKeyboardMonitor()
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Only intercept when our window is key (avoid interfering with Settings or unrelated modals)
            guard !store.showPairingSheet, !store.showManualConnectSheet else {
                return event
            }
            let isFieldFocused = store.isAnyTextInputFocused || (event.window?.firstResponder is NSTextView)
            if let action = KeyboardShortcutRouter.map(
                keyCode: event.keyCode,
                characters: event.charactersIgnoringModifiers,
                modifiers: event.modifierFlags,
                isTextInputFocused: isFieldFocused
            ) {
                store.handleKeyboardAction(action)
                return nil
            }
            return event
        }
    }

    private func removeKeyboardMonitor() {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }
}

// MARK: - Hold-Aware Hardware Button Primitives

private struct HoldableCircleButton<Content: View>: View {
    let size: CGFloat
    let fill: Color
    let stroke: Color
    let reduceMotion: Bool
    let accessibilityLabel: String
    let accessibilityHint: String
    let onPress: () -> Void
    let onRelease: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var isPressed = false

    var body: some View {
        content()
            .frame(width: size, height: size)
            .background(fill, in: Circle())
            .overlay(Circle().stroke(stroke, lineWidth: 1))
            .scaleEffect(isPressed && !reduceMotion ? 0.95 : 1.0)
            .opacity(isPressed && reduceMotion ? 0.72 : 1.0)
            .animation(reduceMotion ? .easeOut(duration: 0.08) : RemoteTheme.buttonPressSpring, value: isPressed)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !isPressed {
                            isPressed = true
                            onPress()
                        }
                    }
                    .onEnded { _ in
                        isPressed = false
                        onRelease()
                    }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityHint(accessibilityHint)
            .accessibilityAction {
                onPress()
                onRelease()
            }
    }
}

private struct HoldableIconButton: View {
    let systemImage: String
    let tint: Color
    var size: CGSize = CGSize(width: 38, height: 38)
    var iconSize: CGFloat = 14
    let accessibilityLabel: String
    let onPress: () -> Void
    let onRelease: () -> Void

    @State private var isPressed = false

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: iconSize, weight: .semibold))
            .foregroundStyle(isPressed ? tint.opacity(0.65) : tint)
            .frame(width: size.width, height: size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !isPressed {
                            isPressed = true
                            onPress()
                        }
                    }
                    .onEnded { _ in
                        isPressed = false
                        onRelease()
                    }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityAction {
                onPress()
                onRelease()
            }
    }
}
