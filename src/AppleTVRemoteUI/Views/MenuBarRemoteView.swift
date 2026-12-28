import AppKit
import SwiftUI
import AppleTVCore

/// `288×380 pt` Menu Bar Extra popover keeping controls resident when main window is closed.
public struct MenuBarRemoteView: View {
    @Bindable var store: RemoteSessionStore
    var onOpenMainWindow: () -> Void

    public init(store: RemoteSessionStore, onOpenMainWindow: @escaping () -> Void) {
        self.store = store
        self.onOpenMainWindow = onOpenMainWindow
    }

    public var body: some View {
        VStack(spacing: 14) {
            // Header & device switcher
            HStack(spacing: 8) {
                Circle()
                    .fill(store.isConnected ? RemoteTheme.statusConnected : RemoteTheme.statusPairing)
                    .frame(width: 8, height: 8)
                Menu(store.selectedDevice?.displayName ?? "Find Apple TV") {
                    ForEach(store.allDevices) { device in
                        Button(device.displayName) {
                            store.connect(to: device)
                        }
                    }
                    Divider()
                    Button("Rescan") { store.rescan() }
                }
                .menuStyle(.borderlessButton)
                Spacer()
                Text(store.statusLabel)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Divider()

            // Compact D-pad
            VStack(spacing: 8) {
                Button { store.tapButton(.up) } label: {
                    Image(systemName: "chevron.up").frame(width: 56, height: 28)
                }
                HStack(spacing: 10) {
                    Button { store.tapButton(.left) } label: {
                        Image(systemName: "chevron.left").frame(width: 44, height: 34)
                    }
                    Button { store.tapButton(.select) } label: {
                        Text("OK").font(.caption.weight(.bold)).frame(width: 52, height: 34)
                    }
                    .buttonStyle(.borderedProminent)
                    Button { store.tapButton(.right) } label: {
                        Image(systemName: "chevron.right").frame(width: 44, height: 34)
                    }
                }
                Button { store.tapButton(.down) } label: {
                    Image(systemName: "chevron.down").frame(width: 56, height: 28)
                }
            }
            .buttonStyle(.bordered)

            // Transport & volume
            HStack(spacing: 8) {
                Button { store.tapButton(.menu) } label: {
                    Image(systemName: "chevron.backward").frame(maxWidth: .infinity)
                }
                Button { store.tapButton(.home) } label: {
                    Image(systemName: "tv").frame(maxWidth: .infinity)
                }
                Button { store.togglePlayPause() } label: {
                    Image(systemName: "playpause.fill").frame(maxWidth: .infinity)
                }
                Button { store.togglePower() } label: {
                    Image(systemName: "power").frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)

            HStack(spacing: 8) {
                Button { store.toggleMute() } label: {
                    Image(systemName: "speaker.slash.fill").frame(maxWidth: .infinity)
                }
                Button { store.sendVolumeStep(.volumeDown) } label: {
                    Image(systemName: "minus").frame(maxWidth: .infinity)
                }
                Button { store.sendVolumeStep(.volumeUp) } label: {
                    Image(systemName: "plus").frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)

            Divider()

            HStack {
                Button("Open Remote") {
                    onOpenMainWindow()
                }
                .controlSize(.small)

                Button(store.isMiniModeVisible ? "Hide Mini" : "Mini Mode") {
                    store.isMiniModeVisible.toggle()
                }
                .controlSize(.small)

                Spacer()

                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .controlSize(.small)
                .keyboardShortcut("q")
            }
        }
        .padding(14)
        .frame(width: 288)
    }
}
