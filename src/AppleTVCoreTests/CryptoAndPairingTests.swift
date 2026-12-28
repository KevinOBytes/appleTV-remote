import CryptoKit
import Foundation
import Testing
@testable import AppleTVCore

@Suite("HAP Cryptography, Pairing & Keychain Tests")
struct CryptoAndPairingTests {
    @Test("CompanionCipher encrypts/decrypts E_OPACK and rejects tampered bytes or header AAD")
    func cipherRoundTripAndTamperRejection() throws {
        let secret = Data(repeating: 0x42, count: 32)
        var client = CompanionCipher.forClient(sharedSecret: secret)
        var server = CompanionCipher.forServer(sharedSecret: secret)

        let payload = try OPACKCodec.encode(.dictionary([.string("_i"): .string("_hidC")]))
        let frame = try client.encryptFrame(payload: payload)
        #expect(frame.type == .eOpack)
        #expect(frame.payload.count == payload.count + CompanionCipher.authTagLength)

        let decrypted = try server.decryptFrame(frame)
        #expect(decrypted == payload)

        // Flip a bit in ciphertext -> must fail verification
        var tamperedBytes = frame.payload
        tamperedBytes[0] ^= 0x01
        let tamperedFrame = CompanionFrame(type: .eOpack, payload: tamperedBytes)
        var verifier = CompanionCipher.forServer(sharedSecret: secret)
        #expect(throws: AppleTVError.self) {
            _ = try verifier.decryptFrame(tamperedFrame)
        }

        // Replaying frame 0 against server expecting counter 1 -> must fail verification
        #expect(throws: AppleTVError.self) {
            _ = try server.decryptFrame(frame)
        }
    }

    @Test("Full Pair-Setup M1–M6 completes against SimulatedAppleTV with SRP-6a N3072/SHA-512")
    func fullPairSetupAndPairVerify() async throws {
        let (clientChan, serverChan) = await MockTransportChannel.makePair()
        let tv = SimulatedAppleTV(channel: serverChan, deviceID: "TV:00:11:22:33:44", pin: "4829")
        await tv.start()

        let setup = PairSetupClient(controllerID: "MAC-CONTROLLER-1", controllerName: "Test MacBook")
        try await clientChan.send(try setup.makeM1Frame().encode())

        var decoder = CompanionFrameDecoder()
        func nextFrame() async throws -> CompanionFrame {
            while true {
                if let frame = try decoder.nextFrame() { return frame }
                decoder.append(try await clientChan.receive(maxLength: 65_536))
            }
        }

        let m2 = try await nextFrame()
        try setup.processM2(m2)
        try await clientChan.send(try setup.makeM3Frame(pin: "4829").encode())

        let m4 = try await nextFrame()
        let m5 = try setup.processM4AndMakeM5(pin: "4829", m4)
        try await clientChan.send(try m5.encode())

        let m6 = try await nextFrame()
        let creds = try setup.processM6(m6)
        #expect(creds.deviceID == "TV:00:11:22:33:44")
        #expect(creds.controllerID == "MAC-CONTROLLER-1")

        // Now perform Pair-Verify M1–M4 using saved credentials
        let verify = PairVerifyClient(credentials: creds)
        try await clientChan.send(try verify.makeM1Frame().encode())
        let pvM2 = try await nextFrame()
        let pvM3 = try verify.processM2AndMakeM3(pvM2)
        try await clientChan.send(try pvM3.encode())
        let pvM4 = try await nextFrame()
        var clientCipher = try verify.processM4(pvM4)

        // Exchange an encrypted E_OPACK command
        let ping = try OPACKCodec.encode(.dictionary([
            .string("_i"): .string("FetchAttentionState"),
            .string("_t"): .uint(2),
            .string("_x"): .uint(101),
            .string("_c"): .dictionary([:])
        ]))
        try await clientChan.send(try clientCipher.encryptFrame(payload: ping).encode())
        let encResp = try await nextFrame()
        let respPlain = try clientCipher.decryptFrame(encResp)
        let respDict = try OPACKCodec.decodeDictionary(respPlain)
        #expect(respDict[.string("_c")]?["state"]?.uint64Value == UInt64(SystemStatus.awake.rawValue))

        await tv.stop()
    }

    @Test("Pair-Setup rejects wrong PIN cleanly with AppleTVError.invalidPIN")
    func pairSetupWrongPIN() async throws {
        let (clientChan, serverChan) = await MockTransportChannel.makePair()
        let tv = SimulatedAppleTV(channel: serverChan, pin: "9999")
        await tv.start()

        let setup = PairSetupClient()
        try await clientChan.send(try setup.makeM1Frame().encode())

        var decoder = CompanionFrameDecoder()
        func nextFrame() async throws -> CompanionFrame {
            while true {
                if let frame = try decoder.nextFrame() { return frame }
                decoder.append(try await clientChan.receive(maxLength: 65_536))
            }
        }

        try setup.processM2(try await nextFrame())
        try await clientChan.send(try setup.makeM3Frame(pin: "0000").encode())
        let m4 = try await nextFrame()
        #expect(throws: AppleTVError.invalidPIN) {
            _ = try setup.processM4AndMakeM5(pin: "0000", m4)
        }
        await tv.stop()
    }

    @Test("Pair-Verify rejects tampered TV identity signature")
    func pairVerifyRejectsBadKey() async throws {
        let (clientChan, serverChan) = await MockTransportChannel.makePair()
        let tv = SimulatedAppleTV(channel: serverChan, deviceID: "TV-AUTH")
        let fakeControllerKey = Curve25519.Signing.PrivateKey()
        await tv.preAuthorize(
            controllerID: "CTRL",
            controllerEd25519PublicKey: fakeControllerKey.publicKey.rawRepresentation
        )
        await tv.start()

        let wrongTVKey = Curve25519.Signing.PrivateKey().publicKey.rawRepresentation
        let creds = PairingCredentials(
            deviceID: "TV-AUTH",
            controllerID: "CTRL",
            controllerEd25519PrivateKey: fakeControllerKey.rawRepresentation,
            accessoryEd25519PublicKey: wrongTVKey
        )
        let verify = PairVerifyClient(credentials: creds)
        try await clientChan.send(try verify.makeM1Frame().encode())

        var decoder = CompanionFrameDecoder()
        while true {
            if let m2 = try decoder.nextFrame() {
                #expect(throws: AppleTVError.self) {
                    _ = try verify.processM2AndMakeM3(m2)
                }
                break
            }
            decoder.append(try await clientChan.receive(maxLength: 65_536))
        }
        await tv.stop()
    }

    @Test("InMemoryCredentialStore round-trips save, load, and delete")
    func credentialStoreRoundTrip() throws {
        let store = InMemoryCredentialStore()
        #expect(try store.loadCredentials(for: "tv-1") == nil)
        let creds = PairingCredentials(
            deviceID: "tv-1",
            accessoryID: "HAP-ID-99",
            controllerID: "mac-1",
            controllerEd25519PrivateKey: Data(repeating: 1, count: 32),
            accessoryEd25519PublicKey: Data(repeating: 2, count: 32)
        )
        try store.saveCredentials(creds)
        #expect(try store.loadCredentials(for: "tv-1") == creds)
        #expect(try store.loadCredentials(for: "tv-1")?.accessoryID == "HAP-ID-99")
        try store.deleteCredentials(for: "tv-1")
        #expect(try store.loadCredentials(for: "tv-1") == nil)
    }

    @Test("Pair-Setup -> Pair-Verify works when Bonjour deviceID differs from TV HAP accessoryID")
    func separateLocalAndAccessoryIDs() async throws {
        let bonjourID = "492283A8-4150-4C45-8432-F51B21C2F144"
        let hapAccessoryID = "TV-HAP-INTERNAL-ID"
        let store = InMemoryCredentialStore()

        let (c1, s1) = await MockTransportChannel.makePair()
        let tv = SimulatedAppleTV(channel: s1, deviceID: hapAccessoryID, pin: "1357")
        await tv.start()

        let client = CompanionClient(credentialStore: store, transportFactory: { c1 })
        let device = AppleTVDevice(id: bonjourID, name: "Living Room", host: "Living-Room.local.", companionPort: 49153)
        try await client.connect(to: device)
        try await client.submitPairingPIN("1357")

        let saved = try #require(try store.loadCredentials(for: bonjourID))
        #expect(saved.deviceID == bonjourID)
        #expect(saved.accessoryID == hapAccessoryID)
        #expect(try await client.fetchSystemStatus() == .awake)

        await client.disconnect()
        await tv.stop()
    }
}
