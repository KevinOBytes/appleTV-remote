import AppKit
import Foundation
import Testing
@testable import AppleTVCore
@testable import AppleTVRemoteUI

@Suite("AppleTVRemoteUI Logic & State Tests")
struct RemoteUITests {
    @Test("KeyboardShortcutRouter maps navigation/media keys and suppresses during text focus")
    func keyboardRouterMappingAndSuppression() {
        #expect(KeyboardShortcutRouter.map(keyCode: 126, characters: nil, modifiers: [], isTextInputFocused: false) == .direction(.up))
        #expect(KeyboardShortcutRouter.map(keyCode: 125, characters: nil, modifiers: [], isTextInputFocused: false) == .direction(.down))
        #expect(KeyboardShortcutRouter.map(keyCode: 36, characters: "\r", modifiers: [], isTextInputFocused: false) == .select)
        #expect(KeyboardShortcutRouter.map(keyCode: 49, characters: " ", modifiers: [], isTextInputFocused: false) == .playPause)
        #expect(KeyboardShortcutRouter.map(keyCode: 0, characters: "w", modifiers: [], isTextInputFocused: false) == .direction(.up))
        #expect(KeyboardShortcutRouter.map(keyCode: 0, characters: "h", modifiers: .shift, isTextInputFocused: false) == .home(controlCenter: true))
        #expect(KeyboardShortcutRouter.map(keyCode: 0, characters: "?", modifiers: .shift, isTextInputFocused: false) == .showCheatSheet)
        #expect(KeyboardShortcutRouter.map(keyCode: 0, characters: "d", modifiers: [.command, .shift], isTextInputFocused: false) == .toggleDeck)
        #expect(KeyboardShortcutRouter.map(keyCode: 0, characters: "m", modifiers: [.command, .shift], isTextInputFocused: false) == .toggleMiniMode)

        // When typing inside RTI/search/PIN fields, single keys & ⌘V must not be hijacked
        #expect(KeyboardShortcutRouter.map(keyCode: 49, characters: " ", modifiers: [], isTextInputFocused: true) == nil)
        #expect(KeyboardShortcutRouter.map(keyCode: 0, characters: "w", modifiers: [], isTextInputFocused: true) == nil)
        #expect(KeyboardShortcutRouter.map(keyCode: 0, characters: "v", modifiers: .command, isTextInputFocused: true) == nil)
        // App search & deck toggle remain accessible
        #expect(KeyboardShortcutRouter.map(keyCode: 0, characters: "l", modifiers: .command, isTextInputFocused: true) == .focusAppSearch)
    }

    @Test("WindowBoundsClamper repositions off-screen windows onto visible display")
    func windowBoundsClamping() {
        let primary = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let fallback = CGRect(x: 100, y: 100, width: 236, height: 340)
        let detachedMonitorRect = CGRect(x: 2000, y: 200, width: 236, height: 340)
        let clamped = WindowBoundsClamper.clamp(detachedMonitorRect, toVisibleScreens: [primary], fallback: fallback)
        #expect(primary.contains(clamped))
        #expect(clamped.size == fallback.size)
    }

    @Test("RemotePreferences persists nicknames and enforces 6 pinned favorites max")
    @MainActor
    func preferencesPersistenceAndPinLimit() {
        let suiteName = "com.tkoresearch.appletv-remote.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = RemotePreferences(defaults: defaults)
        prefs.setNickname("  Media Room  ", for: "TV-1")
        #expect(prefs.nicknames["TV-1"] == "Media Room")

        for i in 1...8 {
            prefs.togglePinnedApp(bundleID: "com.test.app\(i)", for: "TV-1")
        }
        #expect(prefs.pinnedApps(for: "TV-1").count == RemotePreferences.maxPinnedFavorites)
        prefs.togglePinnedApp(bundleID: "com.test.app1", for: "TV-1")
        #expect(prefs.pinnedApps(for: "TV-1").count == 5)

        let reloaded = RemotePreferences(defaults: defaults)
        #expect(reloaded.nicknames["TV-1"] == "Media Room")
        #expect(reloaded.pinnedApps(for: "TV-1").count == 5)
    }

    @Test("SleepTimerController counts down and triggers expiry on wall-clock tick")
    @MainActor
    func sleepTimerExpiry() {
        let timer = SleepTimerController()
        let start = Date(timeIntervalSince1970: 1_000_000)
        var fired = false
        timer.setPreset(.fifteen, now: start) {
            fired = true
        }
        #expect(timer.isActive)
        #expect(timer.formattedCountdown == "15:00")

        timer.tick(now: start.addingTimeInterval(60))
        #expect(timer.formattedCountdown == "14:00")
        #expect(!fired)

        timer.tick(now: start.addingTimeInterval(15 * 60 + 2))
        #expect(fired)
        #expect(!timer.isActive)
        #expect(timer.selectedPreset == .off)
    }

    @Test("UpdateChecker compares semver tags cleanly")
    func updateCheckerSemver() async {
        #expect(UpdateChecker.isVersion("1.2.0", newerThan: "1.1.9"))
        #expect(UpdateChecker.isVersion("v2.0.0", newerThan: "1.99.0"))
        #expect(!UpdateChecker.isVersion("1.0.0", newerThan: "1.0.0"))
        #expect(!UpdateChecker.isVersion("0.9.5", newerThan: "1.0.0"))

        let info = await UpdateChecker.checkLatest(currentVersion: "1.0.0") { _ in
            Data(#"{"tag_name":"v1.1.0","html_url":"https://github.com/KevinOBytes/appleTV-remote/releases/tag/v1.1.0"}"#.utf8)
        }
        #expect(info?.version == "1.1.0")
        #expect(info?.isNewer == true)
    }

    @Test("RemoteSessionStore enforces redacted diagnostics and hold release symmetry")
    @MainActor
    func sessionStoreDiagnosticsAndRelease() async {
        let mockSession = RecordingAppleTVSession()
        let prefs = RemotePreferences(defaults: UserDefaults(suiteName: "com.tkoresearch.test.\(UUID().uuidString)")!)
        let store = RemoteSessionStore(
            preferences: prefs,
            credentialStore: InMemoryCredentialStore(),
            session: mockSession
        )

        store.beginHoldButton(.up, repeatable: false)
        try? await Task.sleep(nanoseconds: 30_000_000)
        store.endHoldButton()
        try? await Task.sleep(nanoseconds: 30_000_000)

        let events = await mockSession.buttons
        let sawPress = events.contains { $0.0 == .up && $0.1 == .press }
        let sawRelease = events.contains { $0.0 == .up && $0.1 == .release }
        #expect(sawPress)
        #expect(sawRelease)

        let diag = store.redactedDiagnosticsReport()
        #expect(diag.contains("AppleTV Remote"))
        #expect(diag.contains("strictly redacted"))
    }

    @Test("App Store build disables external self-updater (Guideline 2.5.2)")
    @MainActor
    func appStoreDisablesUpdateCheck() {
        let mockSession = RecordingAppleTVSession()
        let prefs = RemotePreferences(defaults: UserDefaults(suiteName: "com.tkoresearch.test.\(UUID().uuidString)")!)
        let store = RemoteSessionStore(
            preferences: prefs,
            credentialStore: InMemoryCredentialStore(),
            session: mockSession,
            isAppStoreBuild: true
        )
        #expect(store.isAppStoreBuild == true)
        store.checkForUpdates(force: true)
        #expect(store.isCheckingUpdates == false)
        #expect(store.availableUpdate == nil)
    }
}

private actor RecordingAppleTVSession: AppleTVSession {
    nonisolated let events: AsyncStream<RemoteEvent>
    private let continuation: AsyncStream<RemoteEvent>.Continuation
    private(set) var buttons: [(HidCommand, ButtonAction)] = []

    init() {
        var c: AsyncStream<RemoteEvent>.Continuation!
        events = AsyncStream { c = $0 }
        continuation = c
    }

    func connect(to device: AppleTVDevice) async throws {}
    func submitPairingPIN(_ pin: String) async throws {}
    func disconnect() async {}
    func sendButton(_ command: HidCommand, action: ButtonAction) async throws {
        buttons.append((command, action))
    }
    func sendTouch(_ point: TouchPoint) async throws {}
    func sendMediaControl(_ command: MediaControlCommand, skipSeconds: Double?, volume: Double?) async throws {}
    func sendText(_ text: String, submit: Bool) async throws {}
    func clearText() async throws {}
    func fetchApps() async throws -> [InstalledApp] { [] }
    func launchApp(bundleID: String) async throws {}
}
