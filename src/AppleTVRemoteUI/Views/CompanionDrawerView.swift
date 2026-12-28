import SwiftUI
import AppleTVCore

/// Right-hand collapsible Companion Deck (`340 pt` wide) containing Now Playing,
/// Automatic RTI Live TV Keyboard, Searchable App Launcher + Favorites, and Extended Controls.
public struct CompanionDrawerView: View {
    @Bindable var store: RemoteSessionStore
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var rtiFocused: Bool
    @FocusState private var searchFocused: Bool
    @State private var previousRTI = ""

    public init(store: RemoteSessionStore) {
        self.store = store
    }

    private var cardSurface: Color {
        colorScheme == .dark ? RemoteTheme.surfaceDark : RemoteTheme.surfaceLight
    }

    private var rimStroke: Color {
        colorScheme == .dark ? Color.white.opacity(0.09) : Color.black.opacity(0.10)
    }

    public var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 14) {
                nowPlayingCard
                rtiKeyboardCard
                appLauncherCard
                extendedControlsCard
            }
            .padding(16)
        }
        .frame(width: 340)
        .background(colorScheme == .dark ? Color.black.opacity(0.18) : Color.black.opacity(0.03))
        .onChange(of: store.focusRTIKeyboardRequestCount) { _, _ in
            rtiFocused = true
        }
        .onChange(of: store.focusAppSearchRequestCount) { _, _ in
            searchFocused = true
        }
        .onChange(of: rtiFocused) { _, focused in
            store.isAnyTextInputFocused = focused || searchFocused
        }
        .onChange(of: searchFocused) { _, focused in
            store.isAnyTextInputFocused = focused || rtiFocused
        }
    }

    // MARK: - Now Playing

    private var nowPlayingCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if let art = ArtworkCache.shared.image(for: store.nowPlaying?.artworkData) {
                    Image(nsImage: art)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.secondary.opacity(0.15))
                        .frame(width: 48, height: 48)
                        .overlay {
                            Image(systemName: store.nowPlaying?.state == .playing ? "play.tv.fill" : "tv")
                                .foregroundStyle(.secondary)
                        }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(store.nowPlaying?.title ?? (store.isConnected ? "Ready to Play" : "Not Connected"))
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(store.nowPlaying?.subtitle ?? store.nowPlaying?.appName ?? store.selectedDevice?.displayName ?? "Select an Apple TV")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                if let state = store.nowPlaying?.state, state != .idle {
                    Text(state.rawValue.uppercased())
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(state == .playing ? RemoteTheme.statusConnected.opacity(0.18) : Color.secondary.opacity(0.18), in: Capsule())
                        .foregroundStyle(state == .playing ? RemoteTheme.statusConnected : .secondary)
                }
            }

            if let duration = store.nowPlaying?.durationSeconds, duration > 0 {
                let elapsed = min(max(store.nowPlaying?.elapsedSeconds ?? 0, 0), duration)
                ProgressView(value: elapsed, total: duration)
                    .tint(colorScheme == .dark ? RemoteTheme.accentIceDark : RemoteTheme.accentIceLight)
                HStack {
                    Text(formatTime(elapsed))
                    Spacer()
                    Text(formatTime(duration))
                }
                .font(.system(.caption2, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(cardSurface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(rimStroke, lineWidth: 1))
    }

    // MARK: - RTI Live TV Keyboard

    private var rtiKeyboardCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(
                    store.activeTextInput?.prompt ?? "TV Keyboard",
                    systemImage: store.activeTextInput?.isSecureTextEntry == true ? "lock.fill" : "keyboard"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(store.activeTextInput != nil ? (colorScheme == .dark ? RemoteTheme.accentIceDark : RemoteTheme.accentIceLight) : .secondary)
                Spacer()
                if store.activeTextInput != nil {
                    Text("ACTIVE")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(RemoteTheme.statusConnected)
                }
            }

            Group {
                if store.activeTextInput?.isSecureTextEntry == true {
                    SecureField("Enter password for Apple TV", text: $store.rtiDraftText)
                        .focused($rtiFocused)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit {
                            store.sendRTIText(store.rtiDraftText, submit: true)
                            store.rtiDraftText = ""
                            previousRTI = ""
                        }
                } else {
                    TextField("Type or paste text to Apple TV", text: $store.rtiDraftText)
                        .focused($rtiFocused)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit {
                            store.sendRTIText(store.preferences.liveKeyboardStream ? "" : store.rtiDraftText, submit: true)
                            previousRTI = store.rtiDraftText
                        }
                        .onChange(of: store.rtiDraftText) { _, newValue in
                            guard store.preferences.liveKeyboardStream else { return }
                            if newValue.hasPrefix(previousRTI), newValue.count > previousRTI.count {
                                let delta = String(newValue.dropFirst(previousRTI.count))
                                store.sendRTIText(delta, submit: false)
                            }
                            previousRTI = newValue
                        }
                }
            }

            HStack(spacing: 8) {
                Button("Paste", systemImage: "doc.on.clipboard") {
                    store.pasteClipboardToTV()
                }
                .controlSize(.small)

                Button("Clear", systemImage: "xmark.circle") {
                    store.clearRTIText()
                    previousRTI = ""
                }
                .controlSize(.small)

                Spacer()

                Button("Send", systemImage: "paperplane.fill") {
                    store.sendRTIText(store.rtiDraftText, submit: false)
                    previousRTI = store.rtiDraftText
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(store.rtiDraftText.isEmpty)
            }
        }
        .padding(12)
        .background(cardSurface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14).stroke(
                store.activeTextInput != nil
                    ? (colorScheme == .dark ? RemoteTheme.accentIceDark.opacity(0.6) : RemoteTheme.accentIceLight.opacity(0.6))
                    : rimStroke,
                lineWidth: 1
            )
        )
    }

    // MARK: - App Launcher & Favorites

    private var appLauncherCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Apps", systemImage: "square.grid.2x2")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    store.refreshApps()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .disabled(!store.isConnected || store.isLoadingApps)
                .accessibilityLabel("Refresh installed apps")
            }

            if !store.pinnedApps.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(store.pinnedApps) { app in
                            Button {
                                store.launchApp(bundleID: app.bundleID)
                            } label: {
                                Label(app.name, systemImage: "star.fill")
                                    .font(.caption2.weight(.medium))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(Color.accentColor.opacity(0.14), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Launch pinned app \(app.name)")
                        }
                    }
                }
            }

            TextField("Search apps (⌘L)", text: $store.appSearchQuery)
                .focused($searchFocused)
                .textFieldStyle(.roundedBorder)
                .onSubmit {
                    if let first = store.filteredApps.first {
                        store.launchApp(bundleID: first.bundleID)
                    }
                }

            if store.filteredApps.isEmpty {
                Text(store.isConnected ? "No matching apps found." : "Connect to an Apple TV to browse installed apps.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 8)
            } else {
                VStack(spacing: 4) {
                    ForEach(store.filteredApps.prefix(12)) { app in
                        HStack {
                            Button {
                                store.launchApp(bundleID: app.bundleID)
                            } label: {
                                HStack {
                                    Text(app.name)
                                        .font(.caption.weight(.medium))
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                store.togglePinApp(app.bundleID)
                            } label: {
                                let pinned = store.selectedDevice.map {
                                    store.preferences.isPinned(bundleID: app.bundleID, for: $0.id)
                                } ?? false
                                Image(systemName: pinned ? "star.fill" : "star")
                                    .font(.caption2)
                                    .foregroundStyle(pinned ? .yellow : .secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Pin \(app.name)")
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                    }
                }
            }
        }
        .padding(12)
        .background(cardSurface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(rimStroke, lineWidth: 1))
    }

    // MARK: - Extended Controls & Sleep Timer

    private var extendedControlsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Controls & Sleep Timer", systemImage: "slider.horizontal.3")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                compactAction(icon: "gobackward.10", label: "Skip Back 10s") { store.skip(seconds: -10) }
                compactAction(icon: "goforward.10", label: "Skip Forward 10s") { store.skip(seconds: 10) }
                compactAction(icon: "captions.bubble", label: "Captions") { store.toggleCaptions() }
                compactAction(icon: "sparkles.tv", label: "Screensaver") { store.tapButton(.screensaver) }
            }

            HStack(spacing: 8) {
                compactAction(icon: "chevron.up.square", label: "Channel Up") { store.tapButton(.channelUp) }
                compactAction(icon: "chevron.down.square", label: "Channel Down") { store.tapButton(.channelDown) }
                compactAction(icon: "list.bullet.rectangle", label: "Guide") { store.tapButton(.guide) }
            }

            HStack {
                Image(systemName: "moon.zzz")
                    .font(.caption)
                    .foregroundStyle(store.sleepTimer.isActive ? RemoteTheme.accentIceDark : .secondary)
                Picker("Sleep Timer", selection: Binding(
                    get: { store.sleepTimer.selectedPreset },
                    set: { store.setSleepTimer($0) }
                )) {
                    ForEach(SleepTimerPreset.allCases) { preset in
                        Text(preset.label).tag(preset)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                if store.sleepTimer.isActive {
                    Text(store.sleepTimer.formattedCountdown)
                        .font(.system(.caption, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(RemoteTheme.accentIceDark)
                }
            }
        }
        .padding(12)
        .background(cardSurface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(rimStroke, lineWidth: 1))
    }

    private func compactAction(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .frame(maxWidth: .infinity, minHeight: 30)
                .background(Color.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    private func formatTime(_ seconds: Double) -> String {
        let total = max(Int(seconds.rounded()), 0)
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%02d:%02d", m, s)
    }
}
