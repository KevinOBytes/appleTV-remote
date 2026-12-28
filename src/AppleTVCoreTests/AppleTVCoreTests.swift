import Foundation
import Testing
@testable import AppleTVCore

@Suite("AppleTVCore Starter Contract Tests")
struct AppleTVCoreTests {
    @Test("HidCommand codes match Companion protocol specification")
    func hidCommandCodes() {
        #expect(HidCommand.up.rawValue == 1)
        #expect(HidCommand.down.rawValue == 2)
        #expect(HidCommand.left.rawValue == 3)
        #expect(HidCommand.right.rawValue == 4)
        #expect(HidCommand.menu.rawValue == 5)
        #expect(HidCommand.select.rawValue == 6)
        #expect(HidCommand.home.rawValue == 7)
        #expect(HidCommand.volumeUp.rawValue == 8)
        #expect(HidCommand.volumeDown.rawValue == 9)
        #expect(HidCommand.siri.rawValue == 10)
        #expect(HidCommand.screensaver.rawValue == 11)
        #expect(HidCommand.sleep.rawValue == 12)
        #expect(HidCommand.wake.rawValue == 13)
        #expect(HidCommand.playPause.rawValue == 14)
        #expect(HidCommand.channelUp.rawValue == 15)
        #expect(HidCommand.channelDown.rawValue == 16)
        #expect(HidCommand.guide.rawValue == 17)
        #expect(HidCommand.pageUp.rawValue == 18)
        #expect(HidCommand.pageDown.rawValue == 19)
        #expect(HidCommand.allCases.count == 19)
    }

    @Test("MediaControlCommand codes match Companion _mcc specification")
    func mediaControlCommandCodes() {
        #expect(MediaControlCommand.play.rawValue == 1)
        #expect(MediaControlCommand.pause.rawValue == 2)
        #expect(MediaControlCommand.nextTrack.rawValue == 3)
        #expect(MediaControlCommand.previousTrack.rawValue == 4)
        #expect(MediaControlCommand.getVolume.rawValue == 5)
        #expect(MediaControlCommand.setVolume.rawValue == 6)
        #expect(MediaControlCommand.skipBy.rawValue == 7)
        #expect(MediaControlCommand.fastForwardBegin.rawValue == 8)
        #expect(MediaControlCommand.fastForwardEnd.rawValue == 9)
        #expect(MediaControlCommand.rewindBegin.rawValue == 10)
        #expect(MediaControlCommand.rewindEnd.rawValue == 11)
        #expect(MediaControlCommand.getCaptionSettings.rawValue == 12)
        #expect(MediaControlCommand.setCaptionSettings.rawValue == 13)
        #expect(MediaControlCommand.allCases.count == 13)
    }

    @Test("AppleTVDevice displayName prefers non-empty nickname and round-trips Codable")
    func deviceModelCodableAndNickname() throws {
        let fixedDate = Date(timeIntervalSince1970: 1_766_865_000)
        var device = AppleTVDevice(
            id: "AA:BB:CC:DD:EE:FF",
            name: "Apple TV",
            nickname: "  Living Room 4K  ",
            modelIdentifier: "AppleTV14,1",
            host: "192.168.1.42",
            companionPort: 49152,
            airPlayPort: 7000,
            osVersion: "18.2",
            isPaired: true,
            lastSeen: fixedDate
        )
        #expect(device.displayName == "Living Room 4K")

        let data = try JSONEncoder().encode(device)
        let decoded = try JSONDecoder().decode(AppleTVDevice.self, from: data)
        #expect(decoded == device)

        device.nickname = "   "
        #expect(device.displayName == "Apple TV")
    }

    @Test("TouchPoint clamps normalized coordinates to 0.0...1.0")
    func touchPointClamping() {
        let point = TouchPoint(x: -0.4, y: 1.8, phase: .hold)
        #expect(point.x == 0.0)
        #expect(point.y == 1.0)
        #expect(point.phase == .hold)
    }

    @Test("ConnectionState and ButtonAction wire invariants")
    func connectionStateAndButtonAction() {
        #expect(ButtonAction.press.rawValue == 1)
        #expect(ButtonAction.release.rawValue == 2)
        #expect(ConnectionState.idle != ConnectionState.discovering)
        #expect(ConnectionState.connected(deviceID: "tv-1") == ConnectionState.connected(deviceID: "tv-1"))
    }
}
