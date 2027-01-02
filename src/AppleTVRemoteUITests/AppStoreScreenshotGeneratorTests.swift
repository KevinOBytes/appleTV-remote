import AppKit
import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import AppleTVCore
@testable import AppleTVRemoteUI

private final class ScreenshotMockSession: AppleTVSession, @unchecked Sendable {
    let events: AsyncStream<RemoteEvent>
    private let continuation: AsyncStream<RemoteEvent>.Continuation

    init() {
        let (stream, continuation) = AsyncStream<RemoteEvent>.makeStream()
        self.events = stream
        self.continuation = continuation
    }

    func yield(_ event: RemoteEvent) {
        continuation.yield(event)
    }

    func connect(to device: AppleTVDevice) async throws {}
    func submitPairingPIN(_ pin: String) async throws {}
    func disconnect() async {}
    func sendButton(_ command: HidCommand, action: ButtonAction) async throws {}
    func sendTouch(_ point: TouchPoint) async throws {}
    func sendMediaControl(_ command: MediaControlCommand, skipSeconds: Double?, volume: Double?) async throws {}
    func sendText(_ text: String, submit: Bool) async throws {}
    func clearText() async throws {}
    func fetchApps() async throws -> [InstalledApp] { Self.sampleApps }
    func launchApp(bundleID: String) async throws {}

    static let sampleApps: [InstalledApp] = [
        InstalledApp(bundleID: "com.apple.TVWatchList", name: "Apple TV+"),
        InstalledApp(bundleID: "com.netflix.Netflix", name: "Netflix"),
        InstalledApp(bundleID: "com.google.ios.youtube", name: "YouTube"),
        InstalledApp(bundleID: "com.disney.disneyplus", name: "Disney+"),
        InstalledApp(bundleID: "com.plexapp.plex", name: "Plex"),
        InstalledApp(bundleID: "com.spotify.client", name: "Spotify"),
        InstalledApp(bundleID: "com.firecore.infuse", name: "Infuse"),
        InstalledApp(bundleID: "com.apple.TVSettings", name: "Settings")
    ]
}

@Suite("App Store Screenshot Generator")
struct AppStoreScreenshotGeneratorTests {
    @Test("Generate Mac App Store 2560x1600 screenshots when opted in")
    @MainActor
    func generateAppStoreScreenshots() async throws {
        guard ProcessInfo.processInfo.environment["GENERATE_APPSTORE_SCREENSHOTS"] == "1" else { return }

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)

        let rootDir = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // AppleTVRemoteUITests
            .deletingLastPathComponent() // src
            .deletingLastPathComponent() // repo root
        let outputDir = rootDir.appendingPathComponent("dist/appstore-assets/screenshots", isDirectory: true)
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

        let suiteName = "com.tkoresearch.appletv-remote.screenshots.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = RemotePreferences(defaults: defaults)
        prefs.togglePinnedApp(bundleID: "com.apple.TVWatchList", for: "LIVING-ROOM-TV")
        prefs.togglePinnedApp(bundleID: "com.netflix.Netflix", for: "LIVING-ROOM-TV")
        prefs.togglePinnedApp(bundleID: "com.google.ios.youtube", for: "LIVING-ROOM-TV")
        prefs.togglePinnedApp(bundleID: "com.plexapp.plex", for: "LIVING-ROOM-TV")

        let mockSession = ScreenshotMockSession()
        let device = AppleTVDevice(
            id: "LIVING-ROOM-TV",
            name: "Living Room",
            modelIdentifier: "AppleTV14,1",
            host: "living-room.local",
            companionPort: 49153,
            airPlayPort: 7000,
            osVersion: "26.6.1",
            isPaired: true
        )

        let store = RemoteSessionStore(
            preferences: prefs,
            credentialStore: InMemoryCredentialStore(),
            session: mockSession,
            isAppStoreBuild: true
        )
        store.selectedDevice = device
        store.isDeckExpanded = true

        let artwork = Self.makeArtworkPNG(width: 240, height: 240)
        mockSession.yield(.connectionStateChanged(.connected(deviceID: device.id)))
        mockSession.yield(.appsUpdated(ScreenshotMockSession.sampleApps))
        mockSession.yield(.nowPlayingUpdated(NowPlayingInfo(
            title: "Severance",
            subtitle: "S2 · E1 — Hello, Ms. Cobel",
            appBundleID: "com.apple.TVWatchList",
            appName: "Apple TV+",
            state: .playing,
            elapsedSeconds: 1420,
            durationSeconds: 3180,
            artworkData: artwork
        )))
        await Self.pumpMainRunLoop(milliseconds: 180)

        // 1. Dark Mode Standard Remote + Companion Deck
        let shot1Main = Self.renderView(
            RemoteMainView(store: store)
                .environment(\.colorScheme, .dark),
            size: CGSize(width: RemoteTheme.deckWidth, height: RemoteTheme.standardHeight),
            isDark: true
        )
        try Self.writeCompositeScreenshot(
            to: outputDir.appendingPathComponent("01-remote-and-deck.png"),
            isDark: true,
            badge: "TKO REMOTE FOR APPLE TV",
            headline: "Siri Remote & Companion Deck on Your Mac",
            subhead: "Trackpad clickpad, live Now Playing telemetry, and one-click app launching.",
            items: [
                CompositeItem(image: shot1Main, centerOffsetX: 0, cornerRadius: 20, targetHeight: 1120)
            ]
        )

        // 2. Dark Mode Live TV Keyboard (RTI)
        mockSession.yield(.textInputStarted(TextInputSession(
            prompt: "Search Apple TV",
            currentText: "Severance",
            isSecureTextEntry: false
        )))
        await Self.pumpMainRunLoop(milliseconds: 180)
        let shot2Main = Self.renderView(
            RemoteMainView(store: store)
                .environment(\.colorScheme, .dark),
            size: CGSize(width: RemoteTheme.deckWidth, height: RemoteTheme.standardHeight),
            isDark: true
        )
        try Self.writeCompositeScreenshot(
            to: outputDir.appendingPathComponent("02-live-tv-keyboard.png"),
            isDark: true,
            badge: "AUTOMATIC LIVE TV KEYBOARD",
            headline: "Type Directly on Your Apple TV",
            subhead: "Automatic Live TV Keyboard (RTI) with clean clipboard paste.",
            items: [
                CompositeItem(image: shot2Main, centerOffsetX: 0, cornerRadius: 20, targetHeight: 1120)
            ]
        )

        // 3. Dark Mode Floating Mini Remote & Menu Bar Extra
        mockSession.yield(.textInputStopped)
        await Self.pumpMainRunLoop(milliseconds: 120)
        let miniShot = Self.renderView(
            MiniRemoteView(store: store, onExpand: {})
                .frame(width: RemoteTheme.miniWidth, height: RemoteTheme.miniHeight)
                .background(RemoteTheme.chassisDark)
                .environment(\.colorScheme, .dark),
            size: CGSize(width: RemoteTheme.miniWidth, height: RemoteTheme.miniHeight),
            isDark: true
        )
        let menuBarShot = Self.renderView(
            MenuBarRemoteView(store: store, onOpenMainWindow: {})
                .frame(width: 288, height: 380)
                .background(RemoteTheme.chassisDark)
                .environment(\.colorScheme, .dark),
            size: CGSize(width: 288, height: 380),
            isDark: true
        )
        try Self.writeCompositeScreenshot(
            to: outputDir.appendingPathComponent("03-mini-remote-and-menubar.png"),
            isDark: true,
            badge: "ALWAYS WITHIN REACH",
            headline: "Floating Mini Remote & Menu Bar Extra",
            subhead: "Always-on-top Picture-in-Picture control or instant Menu Bar access.",
            items: [
                CompositeItem(image: miniShot, centerOffsetX: -390, cornerRadius: 60, targetHeight: 860),
                CompositeItem(image: menuBarShot, centerOffsetX: 350, cornerRadius: 18, targetHeight: 960)
            ]
        )

        // 4. Light Mode Standard Remote & Keyboard Shortcuts Cheat Sheet
        store.isDeckExpanded = false
        await Self.pumpMainRunLoop(milliseconds: 180)
        let lightRemoteShot = Self.renderView(
            RemoteMainView(store: store)
                .environment(\.colorScheme, .light),
            size: CGSize(width: RemoteTheme.standardWidth, height: RemoteTheme.standardHeight),
            isDark: false
        )
        let shortcutsShot = Self.renderView(
            KeyboardShortcutsSheetView()
                .frame(width: 400, height: 480)
                .background(Color.white)
                .environment(\.colorScheme, .light),
            size: CGSize(width: 400, height: 480),
            isDark: false
        )
        try Self.writeCompositeScreenshot(
            to: outputDir.appendingPathComponent("04-light-mode-and-shortcuts.png"),
            isDark: false,
            badge: "NATIVE MACOS EXPERIENCE",
            headline: "Designed for macOS — Light & Dark Modes",
            subhead: "Full keyboard shortcuts, Force Touch haptics, and VoiceOver support.",
            items: [
                CompositeItem(image: lightRemoteShot, centerOffsetX: -430, cornerRadius: 20, targetHeight: 1120),
                CompositeItem(image: shortcutsShot, centerOffsetX: 290, cornerRadius: 18, targetHeight: 920)
            ]
        )
    }

    // MARK: - Rendering Helpers

    private struct CompositeItem {
        let image: CGImage
        let centerOffsetX: CGFloat
        let cornerRadius: CGFloat
        let targetHeight: CGFloat
    }

    @MainActor
    private static func pumpMainRunLoop(milliseconds: Int) async {
        try? await Task.sleep(nanoseconds: UInt64(milliseconds) * 1_000_000)
        drainMainRunLoop(iterations: 6)
    }

    @MainActor
    private static func drainMainRunLoop(iterations: Int) {
        for _ in 0..<iterations {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.015))
        }
    }

    @MainActor
    private static func renderView<V: View>(_ view: V, size: CGSize, isDark: Bool) -> CGImage {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        window.backgroundColor = isDark
            ? NSColor(red: 0.067, green: 0.075, blue: 0.094, alpha: 1)
            : NSColor(red: 0.949, green: 0.957, blue: 0.969, alpha: 1)
        window.isOpaque = true

        let hosting = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.appearance = window.appearance
        window.contentView = hosting
        window.layoutIfNeeded()
        hosting.layoutSubtreeIfNeeded()

        for _ in 0..<6 {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.02))
        }
        window.displayIfNeeded()

        let scale = 2
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width) * scale,
            pixelsHigh: Int(size.height) * scale,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        rep.size = size
        hosting.cacheDisplay(in: hosting.bounds, to: rep)

        return rep.cgImage!
    }

    private static func writeCompositeScreenshot(
        to url: URL,
        isDark: Bool,
        badge: String,
        headline: String,
        subhead: String,
        items: [CompositeItem]
    ) throws {
        let width = 2560
        let height = 1600
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let bytesPerRow = width * 4

        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            throw NSError(domain: "ScreenshotGenerator", code: 1)
        }

        // Rich opaque background gradient
        let gradColors: [CGColor] = isDark
            ? [
                CGColor(srgbRed: 0.043, green: 0.059, blue: 0.106, alpha: 1),
                CGColor(srgbRed: 0.075, green: 0.098, blue: 0.165, alpha: 1),
                CGColor(srgbRed: 0.031, green: 0.043, blue: 0.082, alpha: 1)
            ]
            : [
                CGColor(srgbRed: 0.902, green: 0.933, blue: 0.976, alpha: 1),
                CGColor(srgbRed: 0.957, green: 0.969, blue: 0.988, alpha: 1),
                CGColor(srgbRed: 0.878, green: 0.914, blue: 0.961, alpha: 1)
            ]
        let gradient = CGGradient(colorsSpace: colorSpace, colors: gradColors as CFArray, locations: [0, 0.52, 1])!
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: 0, y: CGFloat(height)),
            end: CGPoint(x: CGFloat(width), y: 0),
            options: []
        )

        // Subtle radial ambient glow behind featured UI
        let glowColor = isDark
            ? CGColor(srgbRed: 0.14, green: 0.50, blue: 0.82, alpha: 0.24)
            : CGColor(srgbRed: 0.08, green: 0.54, blue: 0.86, alpha: 0.16)
        let glowClear = isDark
            ? CGColor(srgbRed: 0.14, green: 0.50, blue: 0.82, alpha: 0)
            : CGColor(srgbRed: 0.08, green: 0.54, blue: 0.86, alpha: 0)
        let glow = CGGradient(colorsSpace: colorSpace, colors: [glowColor, glowClear] as CFArray, locations: [0, 1])!
        ctx.drawRadialGradient(
            glow,
            startCenter: CGPoint(x: CGFloat(width) * 0.5, y: CGFloat(height) * 0.42),
            startRadius: 0,
            endCenter: CGPoint(x: CGFloat(width) * 0.5, y: CGFloat(height) * 0.42),
            endRadius: 960,
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )

        // Draw typography using NSGraphicsContext flipped to top-left origin? Easier with bottom-left coordinates.
        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx

        let badgeColor = isDark
            ? NSColor(srgbRed: 0.35, green: 0.78, blue: 0.99, alpha: 1)
            : NSColor(srgbRed: 0.01, green: 0.45, blue: 0.72, alpha: 1)
        let headlineColor = isDark
            ? NSColor(srgbRed: 0.96, green: 0.97, blue: 0.99, alpha: 1)
            : NSColor(srgbRed: 0.06, green: 0.09, blue: 0.15, alpha: 1)
        let subheadColor = isDark
            ? NSColor(srgbRed: 0.72, green: 0.77, blue: 0.86, alpha: 1)
            : NSColor(srgbRed: 0.28, green: 0.34, blue: 0.44, alpha: 1)

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center

        let badgeAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 24, weight: .bold),
            .foregroundColor: badgeColor,
            .kern: 2.2,
            .paragraphStyle: paragraph
        ]
        let headlineAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 64, weight: .bold),
            .foregroundColor: headlineColor,
            .paragraphStyle: paragraph
        ]
        let subheadAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 32, weight: .medium),
            .foregroundColor: subheadColor,
            .paragraphStyle: paragraph
        ]

        (badge as NSString).draw(in: NSRect(x: 120, y: 1472, width: CGFloat(width - 240), height: 42), withAttributes: badgeAttrs)
        (headline as NSString).draw(in: NSRect(x: 120, y: 1384, width: CGFloat(width - 240), height: 84), withAttributes: headlineAttrs)
        (subhead as NSString).draw(in: NSRect(x: 160, y: 1324, width: CGFloat(width - 320), height: 52), withAttributes: subheadAttrs)

        NSGraphicsContext.restoreGraphicsState()

        // Draw each rendered UI panel with soft shadow & crisp rounded rim
        let centerY = CGFloat(665)
        for item in items {
            let aspect = CGFloat(item.image.width) / CGFloat(item.image.height)
            let drawH = item.targetHeight
            let drawW = drawH * aspect
            let rect = CGRect(
                x: CGFloat(width) * 0.5 + item.centerOffsetX - drawW * 0.5,
                y: centerY - drawH * 0.5,
                width: drawW,
                height: drawH
            )
            let path = CGPath(roundedRect: rect, cornerWidth: item.cornerRadius, cornerHeight: item.cornerRadius, transform: nil)

            ctx.saveGState()
            ctx.setShadow(
                offset: CGSize(width: 0, height: -26),
                blur: 64,
                color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: isDark ? 0.62 : 0.24)
            )
            ctx.addPath(path)
            ctx.setFillColor(isDark
                ? CGColor(srgbRed: 0.067, green: 0.075, blue: 0.094, alpha: 1)
                : CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
            ctx.fillPath()
            ctx.restoreGState()

            ctx.saveGState()
            ctx.addPath(path)
            ctx.clip()
            ctx.interpolationQuality = .high
            ctx.draw(item.image, in: rect)
            ctx.restoreGState()

            ctx.saveGState()
            ctx.addPath(path)
            ctx.setStrokeColor(isDark
                ? CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.16)
                : CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.12))
            ctx.setLineWidth(2.5)
            ctx.strokePath()
            ctx.restoreGState()
        }

        // Convert 4-byte RGBx buffer into strict 3-byte opaque 24-bit RGB PNG (hasAlpha: no)
        guard let srcData = ctx.data else {
            throw NSError(domain: "ScreenshotGenerator", code: 2)
        }
        let rgbRep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 3,
            hasAlpha: false,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: width * 3,
            bitsPerPixel: 24
        )!
        guard let dstPtr = rgbRep.bitmapData else {
            throw NSError(domain: "ScreenshotGenerator", code: 3)
        }
        let srcPtr = srcData.assumingMemoryBound(to: UInt8.self)
        let pixelCount = width * height
        for i in 0..<pixelCount {
            dstPtr[i * 3] = srcPtr[i * 4]
            dstPtr[i * 3 + 1] = srcPtr[i * 4 + 1]
            dstPtr[i * 3 + 2] = srcPtr[i * 4 + 2]
        }

        guard let pngData = rgbRep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "ScreenshotGenerator", code: 4)
        }
        try pngData.write(to: url, options: .atomic)
    }

    private static func makeArtworkPNG(width: Int, height: Int) -> Data? {
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        let colors: [CGColor] = [
            CGColor(srgbRed: 0.04, green: 0.25, blue: 0.34, alpha: 1),
            CGColor(srgbRed: 0.09, green: 0.45, blue: 0.56, alpha: 1),
            CGColor(srgbRed: 0.02, green: 0.11, blue: 0.17, alpha: 1)
        ]
        let grad = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: [0, 0.5, 1])!
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: CGFloat(height)), end: CGPoint(x: CGFloat(width), y: 0), options: [])

        // Subtle stylized architectural lines evocative of a prestige sci-fi poster
        ctx.setFillColor(CGColor(srgbRed: 0.56, green: 0.90, blue: 0.98, alpha: 0.28))
        ctx.fillEllipse(in: CGRect(x: 56, y: 84, width: 128, height: 128))
        ctx.setFillColor(CGColor(srgbRed: 0.04, green: 0.16, blue: 0.24, alpha: 0.72))
        ctx.fillEllipse(in: CGRect(x: 84, y: 112, width: 72, height: 72))

        guard let cg = ctx.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
    }
}
