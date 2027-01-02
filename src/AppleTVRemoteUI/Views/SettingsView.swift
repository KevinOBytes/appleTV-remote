import AppKit
import KeyboardShortcuts
import SwiftUI
import AppleTVCore

public extension KeyboardShortcuts.Name {
    @MainActor
    static let toggleRemote = Self("toggleRemote", default: .init(.t, modifiers: [.command, .shift]))
}

/// Bridges global Carbon hotkey registration into `AppleTVRemoteApp` without linking
/// `KeyboardShortcuts` twice across static framework boundaries.
@MainActor
public enum GlobalHotkeyRegistrar {
    public static func registerToggleHandler(_ handler: @escaping @MainActor () -> Void) {
        KeyboardShortcuts.onKeyUp(for: .toggleRemote) {
            Task { @MainActor in
                handler()
            }
        }
    }
}

/// Native macOS HIG Settings window (`⌘,`).
public struct SettingsView: View {
    @Bindable var store: RemoteSessionStore
    @State private var copiedDiagnostics = false

    public init(store: RemoteSessionStore) {
        self.store = store
    }

    public var body: some View {
        TabView {
            generalTab
                .tabItem { Label("General", systemImage: "gearshape") }
            devicesTab
                .tabItem { Label("Devices", systemImage: "tv") }
            controlsTab
                .tabItem { Label("Controls", systemImage: "hand.draw") }
            shortcutsTab
                .tabItem { Label("Shortcuts", systemImage: "keyboard") }
            privacyTab
                .tabItem { Label("Privacy", systemImage: "lock.shield") }
        }
        .frame(width: 480, height: 340)
        .padding(16)
    }

    private var generalTab: some View {
        Form {
            Toggle("Hide Dock Icon (Menu Bar only)", isOn: Binding(
                get: { store.preferences.hideDockIcon },
                set: { newValue in
                    store.preferences.hideDockIcon = newValue
                    NSApp.setActivationPolicy(newValue ? .accessory : .regular)
                }
            ))
            Toggle("Live TV Keyboard Streaming", isOn: Binding(
                get: { store.preferences.liveKeyboardStream },
                set: { store.preferences.liveKeyboardStream = $0 }
            ))
            if !store.isAppStoreBuild {
                Toggle("Check for updates automatically (opt-in)", isOn: Binding(
                    get: { store.preferences.optInUpdateCheck },
                    set: { store.preferences.optInUpdateCheck = $0 }
                ))

                HStack {
                    Button(store.isCheckingUpdates ? "Checking…" : "Check for Updates") {
                        store.checkForUpdates(force: true)
                    }
                    .disabled(store.isCheckingUpdates)
                    if let update = store.availableUpdate {
                        Link("v\(update.version) available", destination: update.releaseURL)
                            .font(.caption)
                    }
                }
            }

            Section("About") {
                Text(store.isAppStoreBuild
                     ? "TKO Remote for Apple TV is an independent macOS utility by TKO Research."
                     : "AppleTV Remote is an independent macOS utility by TKO Research.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("Not affiliated with, endorsed by, or sponsored by Apple Inc. Apple, Apple TV, Siri Remote, macOS, tvOS, and AirPlay are trademarks of Apple Inc.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var devicesTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            if store.allDevices.isEmpty {
                Text("No Apple TVs discovered yet. Make sure your Mac and Apple TV share the same Wi-Fi or Ethernet network.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                List(store.allDevices) { device in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            TextField(device.name, text: Binding(
                                get: { store.preferences.nicknames[device.id] ?? device.name },
                                set: { store.setNickname($0, for: device.id) }
                            ))
                            .textFieldStyle(.plain)
                            .font(.subheadline.weight(.medium))
                            Text("\(device.host) · \(device.isPaired ? "Paired" : "Not Paired")")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Connect") { store.connect(to: device) }
                            .controlSize(.small)
                        Button("Forget", role: .destructive) { store.forgetDevice(device) }
                            .controlSize(.small)
                    }
                }
            }
            HStack {
                Button("Rescan Network") { store.rescan() }
                Button("Add by IP…") { store.showManualConnectSheet = true }
            }
        }
        .padding(8)
    }

    private var controlsTab: some View {
        Form {
            Picker("Clickpad Sensitivity", selection: Binding(
                get: { store.preferences.trackpadSensitivity },
                set: { store.preferences.trackpadSensitivity = $0 }
            )) {
                ForEach(TrackpadSensitivity.allCases) { item in
                    Text(item.label).tag(item)
                }
            }
            Toggle("Natural Scroll Direction", isOn: Binding(
                get: { store.preferences.naturalScroll },
                set: { store.preferences.naturalScroll = $0 }
            ))
            Toggle("Two-Finger Scroll for Volume", isOn: Binding(
                get: { store.preferences.scrollForVolume },
                set: { store.preferences.scrollForVolume = $0 }
            ))
            Toggle("Force Touch Haptic Feedback", isOn: Binding(
                get: { store.preferences.hapticsEnabled },
                set: {
                    store.preferences.hapticsEnabled = $0
                    store.syncFeedbackSettings()
                }
            ))
            Toggle("Mechanical Click Sound", isOn: Binding(
                get: { store.preferences.clickSoundEnabled },
                set: {
                    store.preferences.clickSoundEnabled = $0
                    store.syncFeedbackSettings()
                }
            ))
        }
        .formStyle(.grouped)
    }

    private var shortcutsTab: some View {
        Form {
            KeyboardShortcuts.Recorder("Global Summon / Hide:", name: .toggleRemote)
            Text("Global shortcuts use the native macOS Carbon hotkey API — no Accessibility or Input Monitoring permissions required.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
    }

    private var privacyTab: some View {
        Form {
            Section("100% Local Network") {
                Text("AppleTV Remote communicates exclusively with Apple TVs on your local network. Zero analytics, zero telemetry, and pairing keys are stored only in your macOS Keychain.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Open Local Network Settings") {
                    store.openLocalNetworkSettings()
                }
            }
            Section("Diagnostics") {
                Button(copiedDiagnostics ? "Copied!" : "Copy Redacted Diagnostics") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(store.redactedDiagnosticsReport(), forType: .string)
                    copiedDiagnostics = true
                }
            }
        }
        .formStyle(.grouped)
    }
}
