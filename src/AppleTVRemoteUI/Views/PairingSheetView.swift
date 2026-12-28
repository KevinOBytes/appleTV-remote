import SwiftUI
import AppleTVCore

/// Calm, jargon-free HAP Pair-Setup 4-digit PIN entry sheet.
public struct PairingSheetView: View {
    @Bindable var store: RemoteSessionStore
    @FocusState private var pinFocused: Bool

    public init(store: RemoteSessionStore) {
        self.store = store
    }

    public var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "tv.badge.wifi")
                .font(.system(size: 36))
                .foregroundStyle(.tint)

            VStack(spacing: 6) {
                Text("Pair with \(store.selectedDevice?.displayName ?? "Apple TV")")
                    .font(.headline)
                Text("Enter the 4-digit code shown on your TV screen.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            TextField("0000", text: $store.pairingPIN)
                .focused($pinFocused)
                .font(.system(size: 28, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .multilineTextAlignment(.center)
                .textFieldStyle(.roundedBorder)
                .frame(width: 150)
                .onChange(of: store.pairingPIN) { _, newValue in
                    let digitsOnly = newValue.filter(\.isNumber)
                    if digitsOnly.count > 4 {
                        store.pairingPIN = String(digitsOnly.prefix(4))
                    } else if digitsOnly != newValue {
                        store.pairingPIN = digitsOnly
                    }
                }
                .onSubmit {
                    if store.pairingPIN.count == 4 { store.submitPIN() }
                }

            if let error = store.pairingError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(RemoteTheme.statusOffline)
            }

            HStack(spacing: 12) {
                Button("Cancel") {
                    store.cancelPairing()
                }
                .keyboardShortcut(.cancelAction)

                Button(store.isSubmittingPIN ? "Pairing…" : "Pair") {
                    store.submitPIN()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(store.pairingPIN.count < 4 || store.isSubmittingPIN)
            }
        }
        .padding(24)
        .frame(width: 320)
        .onAppear { pinFocused = true }
    }
}

/// Fallback manual IP/hostname + port sheet for multicast-restricted networks.
public struct ManualConnectSheetView: View {
    @Bindable var store: RemoteSessionStore
    @State private var name = ""
    @State private var host = ""
    @State private var portText = "49152"

    public init(store: RemoteSessionStore) {
        self.store = store
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Add Apple TV by Address")
                .font(.headline)
            Text("Use this if your Apple TV is on another subnet where automatic discovery is blocked.")
                .font(.caption)
                .foregroundStyle(.secondary)

            TextField("Name (optional)", text: $name)
                .textFieldStyle(.roundedBorder)
            TextField("IP address or hostname (e.g. 192.168.1.42)", text: $host)
                .textFieldStyle(.roundedBorder)
            TextField("Companion port", text: $portText)
                .textFieldStyle(.roundedBorder)

            HStack {
                Spacer()
                Button("Cancel") { store.showManualConnectSheet = false }
                    .keyboardShortcut(.cancelAction)
                Button("Connect") {
                    let port = UInt16(portText.trimmingCharacters(in: .whitespaces)) ?? 49152
                    store.addAndConnectManualDevice(name: name, host: host, port: port)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(host.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 340)
    }
}

/// Interactive Keyboard Shortcuts Cheat-Sheet (`?` or `⌘/`).
public struct KeyboardShortcutsSheetView: View {
    @Environment(\.dismiss) private var dismiss

    private let entries: [(String, String)] = [
        ("↑ ↓ ← → or W A S D", "Navigate D-Pad"),
        ("Return / Enter", "Select / OK"),
        ("Esc / Backspace", "Back / Menu"),
        ("H  /  Shift+H", "TV & Home  /  Control Center"),
        ("Space / K", "Play / Pause"),
        ("M", "Mute"),
        ("+ / -", "Volume Up / Down"),
        ("J / L  or  [ / ]", "Skip Back / Forward (±10s)"),
        ("C", "Toggle Captions"),
        ("⌘V", "Paste & Stream Clipboard to TV"),
        ("⌘L  /  ⌘F", "Search Installed Apps"),
        ("⌘R", "Rescan Local Network"),
        ("⌘⇧D", "Toggle Companion Deck"),
        ("⌘⇧M", "Toggle Floating Mini Remote"),
        ("⌘⇧T (customizable)", "Global Summon / Hide"),
        ("?  /  ⌘/", "Keyboard Shortcuts Cheat-Sheet")
    ]

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Keyboard Shortcuts")
                    .font(.headline)
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(entries, id: \.0) { key, desc in
                        HStack {
                            Text(key)
                                .font(.system(.caption, design: .monospaced))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.secondary.opacity(0.14), in: RoundedRectangle(cornerRadius: 6))
                            Spacer()
                            Text(desc)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .frame(maxHeight: 340)
        }
        .padding(20)
        .frame(width: 380)
    }
}
