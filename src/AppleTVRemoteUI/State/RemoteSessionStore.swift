import AppKit
import Foundation
import AppleTVCore

/// Single `@MainActor @Observable` store synchronizing all three macOS surfaces:
/// Standard Remote / Expanded Deck, Floating PiP Mini Remote, and Menu Bar Extra.
@MainActor
@Observable
public final class RemoteSessionStore {
    // Discovery & devices
    public private(set) var discoveredDevices: [AppleTVDevice] = []
    public var selectedDevice: AppleTVDevice?
    public var connectionState: ConnectionState = .idle
    public var systemStatus: SystemStatus = .unknown
    public var permissionDenied = false

    // Pairing UI state
    public var showPairingSheet = false
    public var pairingPIN = ""
    public var pairingError: String?
    public var isSubmittingPIN = false

    // Surface / modal state
    public var isDeckExpanded = false
    public var isMiniModeVisible = false
    public var showManualConnectSheet = false
    public var showCheatSheet = false
    public var isAnyTextInputFocused = false
    public var focusAppSearchRequestCount = 0
    public var focusRTIKeyboardRequestCount = 0
    public var lastRippleDirection: HidCommand?
    public var lastStatusHint: String?

    // RTI Live Keyboard
    public var activeTextInput: TextInputSession?
    public var rtiDraftText = ""

    // Apps & Now Playing
    public private(set) var installedApps: [InstalledApp] = []
    public var appSearchQuery = ""
    public var isLoadingApps = false
    public private(set) var nowPlaying: NowPlayingInfo?

    // Updates
    public let isAppStoreBuild: Bool
    public private(set) var availableUpdate: UpdateInfo?
    public var isCheckingUpdates = false

    // Dependencies
    public let preferences: RemotePreferences
    public let sleepTimer = SleepTimerController()
    public let feedback = FeedbackEngine()

    private let browser: BonjourDeviceBrowser
    private let session: any AppleTVSession
    private let mrpSession: AirPlayMRPSession
    private let credentialStore: any CredentialStoring

    private var discoveryTask: Task<Void, Never>?
    private var sessionEventTask: Task<Void, Never>?
    private var mrpEventTask: Task<Void, Never>?
    private var repeatTask: Task<Void, Never>?
    private var activeHeldButton: HidCommand?
    private var wakeObserver: NSObjectProtocol?
    private var sleepObserver: NSObjectProtocol?
    private var deactivateObserver: NSObjectProtocol?

    public init(
        preferences: RemotePreferences? = nil,
        credentialStore: any CredentialStoring = KeychainCredentialStore(),
        session: (any AppleTVSession)? = nil,
        browser: BonjourDeviceBrowser = BonjourDeviceBrowser(),
        mrpSession: AirPlayMRPSession = AirPlayMRPSession(),
        isAppStoreBuild: Bool = false
    ) {
        let prefs = preferences ?? RemotePreferences()
        self.preferences = prefs
        self.credentialStore = credentialStore
        self.browser = browser
        self.mrpSession = mrpSession
        self.session = session ?? CompanionClient(credentialStore: credentialStore)
        self.isAppStoreBuild = isAppStoreBuild

        feedback.hapticsEnabled = prefs.hapticsEnabled
        feedback.clickSoundEnabled = prefs.clickSoundEnabled

        startListeningToEvents()
        registerLifecycleObservers()
    }

    // MARK: - Computed Helpers

    public var allDevices: [AppleTVDevice] {
        var list = discoveredDevices
        let existingIDs = Set(list.map(\.id))
        for manual in preferences.manualDevices where !existingIDs.contains(manual.id) {
            let isPaired = (try? credentialStore.loadCredentials(for: manual.id)) != nil
            list.append(AppleTVDevice(
                id: manual.id,
                name: manual.name,
                nickname: preferences.nicknames[manual.id],
                host: manual.host,
                companionPort: manual.port,
                isPaired: isPaired
            ))
        }
        return list.map { dev in
            var copy = dev
            copy.nickname = preferences.nicknames[dev.id]
            copy.isPaired = (try? credentialStore.loadCredentials(for: dev.id)) != nil || dev.isPaired
            return copy
        }
    }

    public var isConnected: Bool {
        if case .connected = connectionState { return true }
        return false
    }

    public var statusLabel: String {
        switch connectionState {
        case .idle: return "Ready"
        case .discovering: return "Searching…"
        case .permissionDenied: return "Local Network Off"
        case .connecting: return "Connecting…"
        case .pairing: return "Pairing…"
        case .connected: return "Connected"
        case .reconnecting(_, let attempt): return "Reconnecting (\(attempt))…"
        case .disconnected: return "Offline"
        }
    }

    public var filteredApps: [InstalledApp] {
        let q = appSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return installedApps }
        return installedApps.filter {
            $0.name.lowercased().contains(q) || $0.bundleID.lowercased().contains(q)
        }
    }

    public var pinnedApps: [InstalledApp] {
        guard let deviceID = selectedDevice?.id else { return [] }
        let ids = preferences.pinnedApps(for: deviceID)
        return ids.compactMap { id in
            installedApps.first(where: { $0.bundleID == id }) ?? InstalledApp(bundleID: id, name: shortAppName(for: id))
        }
    }

    // MARK: - Discovery & Lifecycle

    public func startDiscovery() {
        discoveryTask?.cancel()
        permissionDenied = false
        if !isConnected {
            connectionState = .discovering
        }

        discoveryTask = Task { [weak self] in
            guard let self else { return }
            let pairedIDs = self.knownPairedIDs()
            await self.browser.updateMetadata(pairedDeviceIDs: pairedIDs, nicknames: self.preferences.nicknames)

            for await event in await self.browser.discoverEvents() {
                if Task.isCancelled { break }
                switch event {
                case .permissionDenied:
                    self.permissionDenied = true
                    self.connectionState = .permissionDenied
                case let .devicesUpdated(devices):
                    self.discoveredDevices = devices
                    self.autoSelectOrReconnectIfNeeded(from: devices)
                }
            }
        }
    }

    public func rescan() {
        feedback.performTap()
        startDiscovery()
    }

    public func connect(to device: AppleTVDevice) {
        selectedDevice = device
        preferences.lastUsedDeviceID = device.id
        pairingError = nil
        pairingPIN = ""
        permissionDenied = false

        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.session.connect(to: device)
                if self.isConnected {
                    await self.postConnectSetup(for: device)
                }
            } catch AppleTVError.localNetworkPermissionDenied {
                self.permissionDenied = true
                self.connectionState = .permissionDenied
            } catch {
                self.lastStatusHint = "Couldn't reach \(device.displayName)"
            }
        }
    }

    public func addAndConnectManualDevice(name: String, host: String, port: UInt16) {
        let entry = ManualDeviceEntry(name: name, host: host, port: port)
        preferences.addManualDevice(entry)
        let device = AppleTVDevice(
            id: entry.id,
            name: entry.name,
            nickname: preferences.nicknames[entry.id],
            host: entry.host,
            companionPort: entry.port
        )
        showManualConnectSheet = false
        connect(to: device)
    }

    public func submitPIN() {
        let code = pairingPIN.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else { return }
        isSubmittingPIN = true
        pairingError = nil

        Task { [weak self] in
            guard let self else { return }
            defer { self.isSubmittingPIN = false }
            do {
                try await self.session.submitPairingPIN(code)
                self.showPairingSheet = false
                self.pairingPIN = ""
                if let dev = self.selectedDevice {
                    await self.postConnectSetup(for: dev)
                }
            } catch AppleTVError.invalidPIN {
                self.pairingError = "That code didn't match. Check your TV and try again."
                self.pairingPIN = ""
            } catch {
                self.pairingError = "Pairing failed. Please try again."
            }
        }
    }

    public func cancelPairing() {
        showPairingSheet = false
        pairingPIN = ""
        pairingError = nil
        Task { await session.disconnect() }
    }

    public func forgetDevice(_ device: AppleTVDevice) {
        try? credentialStore.deleteCredentials(for: device.id)
        if selectedDevice?.id == device.id {
            installedApps = []
            nowPlaying = nil
            activeTextInput = nil
            Task {
                await mrpSession.stop()
                await session.disconnect()
            }
        }
        if preferences.lastUsedDeviceID == device.id {
            preferences.lastUsedDeviceID = nil
        }
        preferences.removeManualDevice(id: device.id)
        startDiscovery()
    }

    public func setNickname(_ nickname: String, for deviceID: String) {
        preferences.setNickname(nickname, for: deviceID)
        if selectedDevice?.id == deviceID {
            selectedDevice?.nickname = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    // MARK: - Buttons with Press/Release Symmetry & Hold Repeat

    public func tapButton(_ command: HidCommand) {
        feedback.performTap()
        flashRipple(for: command)
        Task { [weak self] in
            guard let self else { return }
            try? await self.session.sendButton(command, action: .press)
            try? await Task.sleep(nanoseconds: 35_000_000)
            try? await self.session.sendButton(command, action: .release)
        }
    }

    public func beginHoldButton(_ command: HidCommand, repeatable: Bool = true) {
        endHoldButton()
        activeHeldButton = command
        feedback.performTap()
        flashRipple(for: command)

        repeatTask = Task { [weak self] in
            guard let self else { return }
            try? await self.session.sendButton(command, action: .press)
            guard repeatable else { return }
            try? await Task.sleep(nanoseconds: 350_000_000)
            while !Task.isCancelled {
                try? await self.session.sendButton(command, action: .release)
                self.feedback.performStep()
                try? await self.session.sendButton(command, action: .press)
                try? await Task.sleep(nanoseconds: 110_000_000)
            }
        }
    }

    public func endHoldButton() {
        repeatTask?.cancel()
        repeatTask = nil
        if let held = activeHeldButton {
            activeHeldButton = nil
            Task { [weak self] in
                try? await self?.session.sendButton(held, action: .release)
            }
        }
    }

    public func sendTouch(_ point: TouchPoint) {
        Task { [weak self] in
            try? await self?.session.sendTouch(point)
        }
    }

    public func sendVolumeStep(_ command: HidCommand) {
        feedback.performStep()
        tapButton(command)
    }

    public func toggleMute() {
        // Companion uses volume toggle / media command fallback
        feedback.performTap()
        Task { [weak self] in
            try? await self?.session.sendMediaControl(.setVolume, skipSeconds: nil, volume: 0.0)
        }
    }

    public func togglePlayPause() {
        tapButton(.playPause)
    }

    public func skip(seconds: Double) {
        feedback.performTap()
        Task { [weak self] in
            try? await self?.session.sendMediaControl(.skipBy, skipSeconds: seconds, volume: nil)
        }
    }

    public func toggleCaptions() {
        feedback.performTap()
        Task { [weak self] in
            try? await self?.session.sendMediaControl(.setCaptionSettings, skipSeconds: nil, volume: nil)
        }
    }

    public func togglePower() {
        feedback.performTap()
        if systemStatus == .asleep {
            tapButton(.wake)
            systemStatus = .awake
        } else {
            tapButton(.sleep)
            systemStatus = .asleep
        }
    }

    // MARK: - RTI Live TV Keyboard & Clipboard

    public func sendRTIText(_ text: String, submit: Bool = false) {
        guard !text.isEmpty || submit else { return }
        Task { [weak self] in
            try? await self?.session.sendText(text, submit: submit)
        }
    }

    public func clearRTIText() {
        rtiDraftText = ""
        Task { [weak self] in
            try? await self?.session.clearText()
        }
    }

    public func pasteClipboardToTV() {
        guard let raw = NSPasteboard.general.string(forType: .string), !raw.isEmpty else { return }
        let sanitized = ClipboardSanitizer.sanitize(raw, singleLine: true)
        guard !sanitized.isEmpty else { return }
        feedback.performTap()
        if activeTextInput?.isSecureTextEntry != true {
            lastStatusHint = "Pasted text to TV"
        }
        sendRTIText(sanitized, submit: false)
    }

    // MARK: - Apps

    public func refreshApps() {
        guard isConnected else { return }
        isLoadingApps = true
        Task { [weak self] in
            guard let self else { return }
            defer { self.isLoadingApps = false }
            if let apps = try? await self.session.fetchApps() {
                self.installedApps = apps
            }
        }
    }

    public func launchApp(bundleID: String) {
        feedback.performTap()
        Task { [weak self] in
            try? await self?.session.launchApp(bundleID: bundleID)
        }
    }

    public func togglePinApp(_ bundleID: String) {
        guard let deviceID = selectedDevice?.id else { return }
        preferences.togglePinnedApp(bundleID: bundleID, for: deviceID)
    }

    // MARK: - Sleep Timer & Feedback Settings

    public func setSleepTimer(_ preset: SleepTimerPreset) {
        sleepTimer.setPreset(preset) { [weak self] in
            self?.tapButton(.sleep)
            self?.systemStatus = .asleep
            self?.lastStatusHint = "Sleep timer expired"
        }
    }

    public func syncFeedbackSettings() {
        feedback.hapticsEnabled = preferences.hapticsEnabled
        feedback.clickSoundEnabled = preferences.clickSoundEnabled
    }

    public func checkForUpdates(force: Bool = false) {
        // Guideline 2.5.2: Mac App Store builds must never include an external self-updater
        guard !isAppStoreBuild else { return }
        guard force || preferences.optInUpdateCheck else { return }
        isCheckingUpdates = true
        let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0"
        Task { [weak self] in
            let info = await UpdateChecker.checkLatest(currentVersion: current)
            self?.availableUpdate = info?.isNewer == true ? info : nil
            self?.isCheckingUpdates = false
        }
    }

    public func handleKeyboardAction(_ action: KeyboardAction) {
        switch action {
        case let .direction(cmd): tapButton(cmd)
        case .select: tapButton(.select)
        case .back: tapButton(.menu)
        case let .home(controlCenter):
            if controlCenter {
                beginHoldButton(.home, repeatable: false)
                Task { [weak self] in
                    try? await Task.sleep(nanoseconds: 550_000_000)
                    self?.endHoldButton()
                }
            } else {
                tapButton(.home)
            }
        case .playPause: togglePlayPause()
        case .mute: toggleMute()
        case .volumeUp: sendVolumeStep(.volumeUp)
        case .volumeDown: sendVolumeStep(.volumeDown)
        case .skipBackward: skip(seconds: -10)
        case .skipForward: skip(seconds: 10)
        case .captionsToggle: toggleCaptions()
        case .pasteToTV: pasteClipboardToTV()
        case .focusAppSearch:
            isDeckExpanded = true
            focusAppSearchRequestCount += 1
        case .rescanDevices: rescan()
        case .toggleDeck: isDeckExpanded.toggle()
        case .toggleMiniMode: isMiniModeVisible.toggle()
        case .showCheatSheet: showCheatSheet.toggle()
        }
    }

    public func openLocalNetworkSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocalNetwork") {
            NSWorkspace.shared.open(url)
        }
    }

    public func redactedDiagnosticsReport() -> String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0"
        let deviceSummary = selectedDevice.map { "\($0.displayName) (\($0.modelIdentifier ?? "unknown"))" } ?? "None"
        return """
        AppleTV Remote v\(version)
        macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)
        Status: \(statusLabel)
        Active Device: \(deviceSummary)
        Discovered Count: \(discoveredDevices.count)
        Paired Entries: \(knownPairedIDs().count)
        (All PINs, keys, nonces, and secure text inputs are strictly redacted.)
        """
    }

    // MARK: - Private Event Wiring

    private func startListeningToEvents() {
        sessionEventTask = Task { [weak self] in
            guard let self else { return }
            for await event in self.session.events {
                if Task.isCancelled { break }
                self.handleSessionEvent(event)
            }
        }
        mrpEventTask = Task { [weak self] in
            guard let self else { return }
            for await update in self.mrpSession.updates {
                if Task.isCancelled { break }
                self.nowPlaying = update
            }
        }
    }

    private func handleSessionEvent(_ event: RemoteEvent) {
        switch event {
        case let .connectionStateChanged(state):
            connectionState = state
            if case let .pairing(_, pairingState) = state {
                if case .awaitingUserPIN = pairingState {
                    showPairingSheet = true
                } else if case let .failed(message) = pairingState {
                    pairingError = message
                } else if case .succeeded = pairingState {
                    showPairingSheet = false
                }
            }
        case let .textInputStarted(info):
            activeTextInput = info
            rtiDraftText = info.currentText
            isDeckExpanded = true
            focusRTIKeyboardRequestCount += 1
        case let .textInputUpdated(info):
            activeTextInput = info
        case .textInputStopped:
            activeTextInput = nil
            rtiDraftText = ""
        case let .nowPlayingUpdated(info):
            nowPlaying = info
        case let .appsUpdated(apps):
            installedApps = apps
        }
    }

    private func postConnectSetup(for device: AppleTVDevice) async {
        refreshApps()
        if let airPlayPort = device.airPlayPort {
            _ = await mrpSession.start(host: device.host, port: airPlayPort)
        }
    }

    private func autoSelectOrReconnectIfNeeded(from devices: [AppleTVDevice]) {
        guard selectedDevice == nil, !devices.isEmpty else { return }
        if let lastID = preferences.lastUsedDeviceID,
           let cached = devices.first(where: { $0.id == lastID }) {
            selectedDevice = cached
            if cached.isPaired && !isConnected {
                connect(to: cached)
            }
        } else if let first = devices.first {
            selectedDevice = first
        }
    }

    private func knownPairedIDs() -> Set<String> {
        var ids = Set<String>()
        for dev in discoveredDevices where (try? credentialStore.loadCredentials(for: dev.id)) != nil {
            ids.insert(dev.id)
        }
        for manual in preferences.manualDevices where (try? credentialStore.loadCredentials(for: manual.id)) != nil {
            ids.insert(manual.id)
        }
        return ids
    }

    private func flashRipple(for command: HidCommand) {
        switch command {
        case .up, .down, .left, .right, .select:
            lastRippleDirection = command
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 180_000_000)
                if self?.lastRippleDirection == command {
                    self?.lastRippleDirection = nil
                }
            }
        default:
            break
        }
    }

    private func shortAppName(for bundleID: String) -> String {
        bundleID.split(separator: ".").last.map(String.init) ?? bundleID
    }

    private func registerLifecycleObservers() {
        let nc = NSWorkspace.shared.notificationCenter
        wakeObserver = nc.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let dev = self.selectedDevice, dev.isPaired else { return }
                self.connect(to: dev)
            }
        }
        sleepObserver = nc.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.endHoldButton()
            }
        }
        deactivateObserver = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.endHoldButton()
            }
        }
    }
}
