import SwiftUI
import AppleTVCore

/// Ultra-compact `236×340 pt` floating Picture-in-Picture Mini Remote view.
public struct MiniRemoteView: View {
    @Bindable var store: RemoteSessionStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var onExpand: () -> Void

    public init(store: RemoteSessionStore, onExpand: @escaping () -> Void = {}) {
        self.store = store
        self.onExpand = onExpand
    }

    private var surface: Color {
        colorScheme == .dark ? RemoteTheme.surfaceDark : RemoteTheme.surfaceLight
    }

    private var rim: Color {
        colorScheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.10)
    }

    public var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 6) {
                Circle()
                    .fill(store.isConnected ? RemoteTheme.statusConnected : RemoteTheme.statusPairing)
                    .frame(width: 7, height: 7)
                Text(store.selectedDevice?.displayName ?? "Apple TV")
                    .font(.system(.caption, design: .rounded, weight: .semibold))
                    .lineLimit(1)
                Spacer()
                Button {
                    onExpand()
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Open Standard Remote")
                .accessibilityLabel("Expand to Standard Remote")

                Button {
                    store.isMiniModeVisible = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close Mini Remote")
            }

            // Compact Clickpad
            ZStack {
                Circle()
                    .fill(surface)
                    .frame(width: 148, height: 148)
                    .overlay(Circle().stroke(rim, lineWidth: 1))

                ClickpadTrackpadView(
                    sensitivity: store.preferences.trackpadSensitivity,
                    naturalScroll: store.preferences.naturalScroll,
                    onDirectionStep: { store.tapButton($0) },
                    onTouchEvent: { store.sendTouch($0) },
                    onClick: { _ in }
                )
                .frame(width: 148, height: 148)
                .clipShape(Circle())

                VStack {
                    miniDir("chevron.up", .up, "Up")
                    Spacer()
                    miniDir("chevron.down", .down, "Down")
                }
                .frame(height: 136)

                HStack {
                    miniDir("chevron.left", .left, "Left")
                    Spacer()
                    miniDir("chevron.right", .right, "Right")
                }
                .frame(width: 136)

                Button {
                    store.tapButton(.select)
                } label: {
                    Circle()
                        .fill(colorScheme == .dark ? RemoteTheme.clickpadCenterDark : RemoteTheme.chassisLight)
                        .frame(width: 56, height: 56)
                        .overlay(Circle().stroke(rim, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Select")
            }

            HStack(spacing: 12) {
                miniBtn("chevron.left", "Back") { store.tapButton(.menu) }
                miniBtn("tv", "Home") { store.tapButton(.home) }
                miniBtn("playpause.fill", "Play or Pause") { store.togglePlayPause() }
            }

            HStack(spacing: 12) {
                miniBtn("speaker.slash.fill", "Mute") { store.toggleMute() }
                miniBtn("minus", "Volume Down") { store.sendVolumeStep(.volumeDown) }
                miniBtn("plus", "Volume Up") { store.sendVolumeStep(.volumeUp) }
            }
        }
        .padding(16)
        .frame(width: RemoteTheme.miniWidth, height: RemoteTheme.miniHeight)
        .background {
            if reduceTransparency {
                colorScheme == .dark ? RemoteTheme.chassisDark : RemoteTheme.chassisLight
            } else {
                Rectangle().fill(.ultraThinMaterial)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(rim, lineWidth: 1))
    }

    private func miniDir(_ icon: String, _ command: HidCommand, _ label: String) -> some View {
        Button {
            store.tapButton(command)
        } label: {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Navigate \(label)")
    }

    private func miniBtn(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 48, height: 34)
                .background(surface, in: Capsule())
                .overlay(Capsule().stroke(rim, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
