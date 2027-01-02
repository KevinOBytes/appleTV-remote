import AppKit
import SwiftUI
import AppleTVRemoteUI

@main
struct AppleTVRemoteApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store: RemoteSessionStore
    @State private var miniController: MiniRemotePanelController

    init() {
        #if MAC_APP_STORE
        let isAppStore = true
        #else
        let isAppStore = false
        #endif
        let sharedStore = RemoteSessionStore(isAppStoreBuild: isAppStore)
        _store = State(initialValue: sharedStore)
        _miniController = State(initialValue: MiniRemotePanelController(store: sharedStore))
        appDelegate.configure(store: sharedStore)
    }

    var body: some Scene {
        WindowGroup("AppleTV Remote") {
            RemoteMainView(store: store)
                .onChange(of: store.isMiniModeVisible) { _, visible in
                    miniController.setVisible(visible)
                }
        }
        .windowResizability(.contentSize)
        .defaultSize(width: RemoteTheme.standardWidth, height: RemoteTheme.standardHeight)
        .commands {
            CommandGroup(after: .windowArrangement) {
                Button("Toggle Companion Deck") {
                    store.isDeckExpanded.toggle()
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])

                Button("Toggle Floating Mini Remote") {
                    store.isMiniModeVisible.toggle()
                }
                .keyboardShortcut("m", modifiers: [.command, .shift])

                Button("Keyboard Shortcuts") {
                    store.showCheatSheet.toggle()
                }
                .keyboardShortcut("/", modifiers: .command)
            }
        }

        MenuBarExtra("AppleTV Remote", systemImage: "appletvremote.gen4.fill") {
            MenuBarRemoteView(store: store, onOpenMainWindow: {
                NSApp.activate(ignoringOtherApps: true)
                if let main = NSApp.windows.first(where: { $0.canBecomeMain }) {
                    main.makeKeyAndOrderFront(nil)
                }
            })
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(store: store)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private weak var store: RemoteSessionStore?

    func configure(store: RemoteSessionStore) {
        self.store = store
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let store else { return }
        NSApp.setActivationPolicy(store.preferences.hideDockIcon ? .accessory : .regular)

        GlobalHotkeyRegistrar.registerToggleHandler { [weak store] in
            if NSApp.isActive {
                NSApp.hide(nil)
            } else {
                store?.startDiscovery()
                NSApp.activate(ignoringOtherApps: true)
                if let main = NSApp.windows.first(where: { $0.canBecomeMain }) {
                    main.makeKeyAndOrderFront(nil)
                }
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep Menu Bar Extra and global hotkey alive when main window closes
        false
    }
}
