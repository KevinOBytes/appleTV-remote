import Foundation
import Testing
@testable import AppleTVCore

@Suite("Companion Session, Discovery & RTI Integration Tests")
struct CompanionSessionTests {
    @Test("DeviceMerger deduplicates Companion and AirPlay records and prioritizes paired devices")
    func deviceMergerDedup() {
        let companion = [
            DiscoveredServiceRecord(
                serviceType: "_companion-link._tcp",
                serviceName: "Bedroom TV",
                host: "bedroom.local",
                port: 49152,
                txtRecords: ["rpBA": "11:22:33:44:55:66", "rpMd": "AppleTV11,1"]
            ),
            DiscoveredServiceRecord(
                serviceType: "_companion-link._tcp",
                serviceName: "Living Room",
                host: "living.local",
                port: 49153,
                txtRecords: ["rpBA": "AA:BB:CC:DD:EE:FF", "rpMd": "AppleTV14,1"]
            )
        ]
        let airplay = [
            DiscoveredServiceRecord(
                serviceType: "_airplay._tcp",
                serviceName: "Living Room",
                host: "living.local",
                port: 7000,
                txtRecords: ["deviceid": "AA:BB:CC:DD:EE:FF", "osvers": "18.2"]
            )
        ]
        let merged = DeviceMerger.merge(
            companionRecords: companion,
            airPlayRecords: airplay,
            pairedDeviceIDs: ["AA:BB:CC:DD:EE:FF"],
            nicknames: ["AA:BB:CC:DD:EE:FF": "Main 4K"]
        )
        #expect(merged.count == 2)
        #expect(merged[0].id == "AA:BB:CC:DD:EE:FF")
        #expect(merged[0].isPaired == true)
        #expect(merged[0].airPlayPort == 7000)
        #expect(merged[0].osVersion == "18.2")
        #expect(merged[0].displayName == "Main 4K")
    }

    @Test("DeviceMerger filters out Macs, iPads, and Roku AirPlay devices and correlates rpMRtID with psi")
    func deviceMergerRealLANFiltering() {
        let routeID = "492283A8-4150-4C45-8432-F51B21C2F144"
        let companion = [
            DiscoveredServiceRecord(
                serviceType: "_companion-link._tcp",
                serviceName: "OASIS",
                host: "oasis.local.",
                port: 54853,
                txtRecords: ["rpMac": "1", "rpBA": "BA:F9:5B:CF:09:C3", "rpVr": "715.2"]
            ),
            DiscoveredServiceRecord(
                serviceType: "_companion-link._tcp",
                serviceName: "Becka MBA",
                host: "Becka-MBA.local.",
                port: 61366,
                txtRecords: ["rpMac": "0", "rpBA": "01:95:66:A0:68:5C", "rpVr": "680.1.1"]
            ),
            DiscoveredServiceRecord(
                serviceType: "_companion-link._tcp",
                serviceName: "iPad Pro (2)",
                host: "iPad-Pro-2.local.",
                port: 49153,
                txtRecords: ["rpMac": "1", "rpBA": "7B:30:F0:A1:59:4D", "rpVr": "715.2"]
            ),
            DiscoveredServiceRecord(
                serviceType: "_companion-link._tcp",
                serviceName: "Living Room",
                host: "Living-Room.local.",
                port: 49153,
                txtRecords: [
                    "rpMd": "AppleTV6,2",
                    "rpMRtID": routeID,
                    "rpBA": "6D:40:73:04:B5:90",
                    "rpVr": "715.2"
                ]
            )
        ]
        let airplay = [
            DiscoveredServiceRecord(
                serviceType: "_airplay._tcp",
                serviceName: "50in TCL Roku TV",
                host: "roku.local.",
                port: 7000,
                txtRecords: ["model": "7101X", "deviceid": "AA:11:22:33:44:55"]
            ),
            DiscoveredServiceRecord(
                serviceType: "_airplay._tcp",
                serviceName: "Living Room",
                host: "Living-Room.local.",
                port: 7000,
                txtRecords: [
                    "model": "AppleTV6,2",
                    "psi": routeID,
                    "deviceid": "4A:22:83:A8:41:50",
                    "osvers": "26.6.1"
                ]
            )
        ]

        let merged = DeviceMerger.merge(companionRecords: companion, airPlayRecords: airplay)
        #expect(merged.count == 1)
        #expect(merged[0].id == routeID)
        #expect(merged[0].name == "Living Room")
        #expect(merged[0].host == "Living-Room.local.")
        #expect(merged[0].companionPort == 49153)
        #expect(merged[0].airPlayPort == 7000)
        #expect(merged[0].modelIdentifier == "AppleTV6,2")
        #expect(merged[0].osVersion == "26.6.1")
    }

    @Test("ClipboardSanitizer strips newlines cleanly for single-line fields")
    func clipboardSanitization() {
        #expect(ClipboardSanitizer.sanitize("  hello\r\nworld\n", singleLine: true) == "hello world")
        #expect(ClipboardSanitizer.sanitize("line1\nline2", singleLine: false) == "line1\nline2")
    }

    @Test("Full CompanionClient lifecycle: Pair-Setup, reconnect, HID, Touch, MCC, Apps, RTI, Wake/Sleep")
    func fullCompanionLifecycle() async throws {
        let store = InMemoryCredentialStore()
        let device = AppleTVDevice(
            id: "TV:AA:BB:CC:DD:EE",
            name: "Simulated 4K",
            host: "127.0.0.1",
            companionPort: 49152
        )

        // First connect triggers Pair-Setup
        let (c1, s1) = await MockTransportChannel.makePair()
        let tv1 = SimulatedAppleTV(channel: s1, deviceID: device.id, pin: "2468")
        await tv1.start()

        let pairClient = CompanionClient(
            credentialStore: store,
            transportFactory: { c1 }
        )

        var eventIterator = pairClient.events.makeAsyncIterator()
        try await pairClient.connect(to: device)
        try await pairClient.submitPairingPIN("2468")

        // Verify credentials were persisted
        let saved = try store.loadCredentials(for: device.id)
        #expect(saved != nil)

        // Verify post-auth handshake executed
        let handshake = await tv1.receivedHandshakeIDs
        #expect(handshake.contains("_systemInfo"))
        #expect(handshake.contains("_touchStart"))
        #expect(handshake.contains("_sessionStart"))
        #expect(handshake.contains("TVRCSessionStart"))

        // Buttons: press & release
        try await pairClient.sendButton(.up, action: .press)
        try await pairClient.sendButton(.up, action: .release)
        try await pairClient.sendButton(.home, action: .press)
        try await pairClient.sendButton(.home, action: .release)
        let buttons = await tv1.recordedButtons
        #expect(buttons.count == 4)
        #expect(buttons[0] == (.up, .press))
        #expect(buttons[1] == (.up, .release))

        // Touch & swipe coordinates (normalized -> 0...1000)
        try await pairClient.sendSwipe(from: (0.2, 0.8), to: (0.8, 0.2), steps: 2, stepDelayMs: 0)

        // Media controls (also acts as an ordered FIFO barrier ensuring all _hidT events were drained)
        try await pairClient.sendMediaControl(.skipBy, skipSeconds: 10, volume: nil)
        try await pairClient.sendMediaControl(.setVolume, skipSeconds: nil, volume: 0.65)
        let touches = await tv1.recordedTouches
        #expect(touches.first?.0 == 200)
        #expect(touches.first?.1 == 800)
        #expect(touches.last?.0 == 800)
        #expect(touches.last?.1 == 200)
        let media = await tv1.recordedMediaCommands
        #expect(media.count == 2)
        #expect(media[0].0 == .skipBy && media[0].1 == 10)
        #expect(media[1].0 == .setVolume && media[1].2 == 0.65)

        // Apps list & launch (bundle ID + URL scheme)
        let apps = try await pairClient.fetchApps()
        #expect(apps.count == 4)
        #expect(apps.first?.name == "Apple TV")
        try await pairClient.launchApp(bundleID: "com.netflix.Netflix")
        try await pairClient.launchApp(bundleID: "https://tv.apple.com")
        let launched = await tv1.launchedTargets
        #expect(launched == ["com.netflix.Netflix", "https://tv.apple.com"])

        // System status + Wake / Sleep
        #expect(try await pairClient.fetchSystemStatus() == .awake)
        try await pairClient.sleep()
        #expect(try await pairClient.fetchSystemStatus() == .asleep)
        try await pairClient.wake()
        #expect(try await pairClient.fetchSystemStatus() == .awake)

        // RTI Live Keyboard push & response
        try await tv1.pushRTISession(prompt: "Enter Password", text: "", isSecure: true)
        var sawSecureRTI = false
        for _ in 0..<12 {
            if let evt = await eventIterator.next() {
                if case let .textInputStarted(info) = evt {
                    sawSecureRTI = info.isSecureTextEntry && info.prompt == "Enter Password"
                    break
                }
            }
        }
        #expect(sawSecureRTI)

        try await pairClient.clearText()
        try await pairClient.sendText("hello\nworld", submit: false)
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(await tv1.rtiClearedCount == 1)
        #expect(await tv1.receivedRTITexts == ["hello world"])

        await pairClient.disconnect()
        await tv1.stop()
    }

    @Test("Reconnect backoff grows exponentially and caps at 8s")
    func reconnectBackoffCurve() {
        #expect(CompanionClient.reconnectDelaySeconds(attempt: 0) == 0.5)
        #expect(CompanionClient.reconnectDelaySeconds(attempt: 1) == 1.0)
        #expect(CompanionClient.reconnectDelaySeconds(attempt: 2) == 2.0)
        #expect(CompanionClient.reconnectDelaySeconds(attempt: 3) == 4.0)
        #expect(CompanionClient.reconnectDelaySeconds(attempt: 4) == 8.0)
        #expect(CompanionClient.reconnectDelaySeconds(attempt: 99) == 8.0)
    }
}
