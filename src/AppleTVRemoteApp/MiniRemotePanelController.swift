import AppKit
import SwiftUI
import AppleTVRemoteUI

/// AppKit floating `NSPanel` controller for the always-on-top Picture-in-Picture Mini Remote (`⌘⇧M`).
@MainActor
final class MiniRemotePanelController {
    private var panel: NSPanel?
    private weak var store: RemoteSessionStore?

    init(store: RemoteSessionStore) {
        self.store = store
    }

    func setVisible(_ visible: Bool) {
        if visible {
            show()
        } else {
            hide()
        }
    }

    func toggle() {
        if panel?.isVisible == true {
            hide()
        } else {
            show()
        }
    }

    private func show() {
        guard let store else { return }
        if panel == nil {
            let hosting = NSHostingController(rootView: MiniRemoteView(store: store, onExpand: { [weak self] in
                store.isMiniModeVisible = false
                self?.hide()
                NSApp.activate(ignoringOtherApps: true)
            }))

            let styleMask: NSWindow.StyleMask = [.nonactivatingPanel, .borderless, .fullSizeContentView]
            let newPanel = NSPanel(
                contentRect: CGRect(x: 0, y: 0, width: RemoteTheme.miniWidth, height: RemoteTheme.miniHeight),
                styleMask: styleMask,
                backing: .buffered,
                defer: false
            )
            newPanel.contentViewController = hosting
            newPanel.isFloatingPanel = true
            newPanel.level = .floating
            newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            newPanel.isOpaque = false
            newPanel.backgroundColor = .clear
            newPanel.hasShadow = true
            newPanel.isMovableByWindowBackground = true

            let screens = NSScreen.screens.map(\.visibleFrame)
            let fallback = CGRect(
                x: (screens.first?.maxX ?? 800) - RemoteTheme.miniWidth - 36,
                y: (screens.first?.minY ?? 100) + 80,
                width: RemoteTheme.miniWidth,
                height: RemoteTheme.miniHeight
            )
            let saved = store.preferences.miniWindowBounds?.cgRect ?? fallback
            let clamped = WindowBoundsClamper.clamp(saved, toVisibleScreens: screens, fallback: fallback)
            newPanel.setFrame(clamped, display: true)

            NotificationCenter.default.addObserver(
                forName: NSWindow.didMoveNotification,
                object: newPanel,
                queue: .main
            ) { [weak store, weak newPanel] _ in
                Task { @MainActor in
                    guard let store, let frame = newPanel?.frame else { return }
                    store.preferences.miniWindowBounds = CodableRect(frame)
                }
            }
            panel = newPanel
        }
        panel?.orderFrontRegardless()
    }

    private func hide() {
        if let frame = panel?.frame {
            store?.preferences.miniWindowBounds = CodableRect(frame)
        }
        panel?.orderOut(nil)
    }
}
