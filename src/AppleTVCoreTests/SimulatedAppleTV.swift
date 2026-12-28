import Crypto
import CryptoKit
import Foundation
import SRP
@testable import AppleTVCore

/// Full in-memory Apple TV Companion Link simulator for deterministic end-to-end tests.
/// Implements SRP-6a Pair-Setup (M1–M6), X25519 Pair-Verify (M1–M4), encrypted `E_OPACK`,
/// `_hidC`, `_hidT`, `_mcc`, `FetchLaunchableApplicationsEvent`, `_launchApp`, `FetchAttentionState`,
/// and RTI `_tiStart`/`_tiD`/`_tiC`.
actor SimulatedAppleTV {
    let deviceID: String
    let pin: String
    let signingKey: Curve25519.Signing.PrivateKey
    var pairedControllers: [String: Data] = [:] // controllerID -> Ed25519 public key
    var installedApps: [String: String] = [
        "com.apple.TVWatchList": "Apple TV",
        "com.netflix.Netflix": "Netflix",
        "com.google.ios.youtube": "YouTube",
        "com.plexapp.plex": "Plex"
    ]
    var systemStatus: SystemStatus = .awake

    private(set) var recordedButtons: [(HidCommand, ButtonAction)] = []
    private(set) var recordedTouches: [(Int, Int, UInt32)] = []
    private(set) var recordedMediaCommands: [(MediaControlCommand, Double?, Double?)] = []
    private(set) var launchedTargets: [String] = []
    private(set) var receivedRTITexts: [String] = []
    private(set) var rtiClearedCount = 0
    private(set) var receivedHandshakeIDs: [String] = []

    var activeRTISessionUUID = UUID()
    var activeRTIPrompt = "Search Movies"
    var activeRTISecure = false

    private let channel: MockTransportChannel
    private var decoder = CompanionFrameDecoder()
    private var cipher: CompanionCipher?
    private var srpServer: SRPServer<Crypto.SHA512>?
    private var srpSalt: Data?
    private var srpVerifier: SRPKey?
    private var srpServerKeys: SRPKeyPair?
    private var srpSharedSecret: Data?
    private var setupEncKey: SymmetricKey?
    private var verifySharedSecret: Data?
    private var verifyKey: SymmetricKey?
    private var verifyEphemeralPub: Data?
    private var verifyClientCurvePub: Data?
    private var task: Task<Void, Never>?

    init(
        channel: MockTransportChannel,
        deviceID: String = "AA:BB:CC:DD:EE:FF",
        pin: String = "1234",
        signingKey: Curve25519.Signing.PrivateKey = Curve25519.Signing.PrivateKey()
    ) {
        self.channel = channel
        self.deviceID = deviceID
        self.pin = pin
        self.signingKey = signingKey
    }

    func preAuthorize(controllerID: String, controllerEd25519PublicKey: Data) {
        pairedControllers[controllerID] = controllerEd25519PublicKey
    }

    func start() {
        task = Task { [weak self] in
            await self?.runLoop()
        }
    }

    func stop() async {
        task?.cancel()
        task = nil
        await channel.close()
    }

    func pushRTISession(prompt: String, text: String = "", isSecure: Bool = false) async throws {
        activeRTISessionUUID = UUID()
        activeRTIPrompt = prompt
        activeRTISecure = isSecure
        let archive = try Self.makeRTIDocumentArchive(
            sessionUUID: activeRTISessionUUID,
            prompt: prompt,
            currentText: text,
            isSecure: isSecure
        )
        try await sendEncrypted(.dictionary([
            .string("_t"): .uint(1),
            .string("_i"): .string("_tiStarted"),
            .string("_c"): .dictionary([
                .string("_tiD"): .data(archive)
            ])
        ]))
    }

    func pushRTIStopped() async throws {
        try await sendEncrypted(.dictionary([
            .string("_t"): .uint(1),
            .string("_i"): .string("_tiStopped"),
            .string("_c"): .dictionary([:])
        ]))
    }

    private func runLoop() async {
        while !Task.isCancelled {
            do {
                let chunk = try await channel.receive(maxLength: 65_536)
                decoder.append(chunk)
                for frame in try decoder.drainFrames() {
                    try await handle(frame)
                }
            } catch {
                break
            }
        }
    }

    private func handle(_ frame: CompanionFrame) async throws {
        switch frame.type {
        case .psStart:
            try await handlePairSetupM1(frame)
        case .psNext:
            try await handlePairSetupNext(frame)
        case .pvStart:
            try await handlePairVerifyM1(frame)
        case .pvNext:
            try await handlePairVerifyM3(frame)
        case .eOpack:
            try await handleEncrypted(frame)
        default:
            break
        }
    }

    // MARK: - Pair-Setup Server (SRP-6a N3072 / SHA-512)

    private func handlePairSetupM1(_ frame: CompanionFrame) async throws {
        let config = SRPConfiguration<Crypto.SHA512>(.N3072, padGeneratorForProof: false)
        let server = SRPServer<Crypto.SHA512>(configuration: config)
        let clientHelper = SRPClient<Crypto.SHA512>(configuration: config)
        let salt = Data((0..<16).map { _ in UInt8.random(in: 0...255) })
        let verifierBig = clientHelper.generatePasswordVerifier(username: "Pair-Setup", password: pin, salt: [UInt8](salt))
        let verifier = SRPKey(verifierBig.bytes, padding: config.sizeN)
        let keys = server.generateKeys(verifier: verifier)

        srpServer = server
        srpSalt = salt
        srpVerifier = verifier
        srpServerKeys = keys

        let tlv = TLV8Codec.encode([
            (.state, Data([0x02])),
            (.salt, salt),
            (.publicKey, Data(keys.public.bytes))
        ])
        try await sendPlain(.psNext, dict: [.string("_pd"): .data(tlv)])
    }

    private func handlePairSetupNext(_ frame: CompanionFrame) async throws {
        let dict = try OPACKCodec.decodeDictionary(frame.payload)
        guard let pd = dict[.string("_pd")]?.dataValue else { return }
        let tlv = try TLV8Codec.decodeTags(pd)
        guard let state = tlv[.state]?.first else { return }

        if state == 0x03 {
            guard
                let clientPub = tlv[.publicKey],
                let clientProof = tlv[.proof],
                let server = srpServer,
                let salt = srpSalt,
                let verifier = srpVerifier,
                let serverKeys = srpServerKeys
            else { return }

            let shared = try server.calculateSharedSecret(
                clientPublicKey: SRPKey([UInt8](clientPub)),
                serverKeys: serverKeys,
                verifier: verifier
            )
            do {
                let serverProof = try server.verifyClientProof(
                    proof: [UInt8](clientProof),
                    username: "Pair-Setup",
                    salt: [UInt8](salt),
                    clientPublicKey: SRPKey([UInt8](clientPub)),
                    serverPublicKey: serverKeys.public,
                    sharedSecret: shared
                )
                srpSharedSecret = Data(shared.bytes)
                let respTLV = TLV8Codec.encode([
                    (.state, Data([0x04])),
                    (.proof, Data(serverProof))
                ])
                try await sendPlain(.psNext, dict: [.string("_pd"): .data(respTLV)])
            } catch {
                let errTLV = TLV8Codec.encode([
                    (.state, Data([0x04])),
                    (.error, Data([HAPErrorCode.authentication.rawValue]))
                ])
                try await sendPlain(.psNext, dict: [.string("_pd"): .data(errTLV)])
            }
        } else if state == 0x05 {
            guard
                let encrypted = tlv[.encryptedData],
                let rawSecret = srpSharedSecret
            else { return }
            let k = Data(CryptoKit.SHA512.hash(data: rawSecret))
            let encKey = HAPCrypto.hkdfSHA512(
                ikm: k,
                salt: "Pair-Setup-Encrypt-Salt",
                info: "Pair-Setup-Encrypt-Info"
            )
            setupEncKey = encKey
            let dec = try HAPCrypto.chaChaOpen(
                combined: encrypted,
                key: encKey,
                nonce: HAPCrypto.paddedNonce(ascii8: "PS-Msg05")
            )
            let inner = try TLV8Codec.decodeTags(dec)
            if let idData = inner[.identifier], let id = String(data: idData, encoding: .utf8), let pub = inner[.publicKey] {
                pairedControllers[id] = pub
            }

            // Build M6 response
            let signPrefix = HAPCrypto.hkdfSHA512Data(
                ikm: k,
                salt: "Pair-Setup-Accessory-Sign-Salt",
                info: "Pair-Setup-Accessory-Sign-Info"
            )
            let tvIDData = Data(deviceID.utf8)
            let tvPubData = signingKey.publicKey.rawRepresentation
            var msg = Data()
            msg.append(signPrefix)
            msg.append(tvIDData)
            msg.append(tvPubData)
            let sig = try signingKey.signature(for: msg)
            let m6Inner = TLV8Codec.encode([
                (.identifier, tvIDData),
                (.publicKey, tvPubData),
                (.signature, sig)
            ])
            let m6Enc = try HAPCrypto.chaChaSeal(
                plaintext: m6Inner,
                key: encKey,
                nonce: HAPCrypto.paddedNonce(ascii8: "PS-Msg06")
            )
            let m6Outer = TLV8Codec.encode([
                (.state, Data([0x06])),
                (.encryptedData, m6Enc)
            ])
            try await sendPlain(.psNext, dict: [.string("_pd"): .data(m6Outer)])
        }
    }

    // MARK: - Pair-Verify Server (X25519 + Ed25519)

    private func handlePairVerifyM1(_ frame: CompanionFrame) async throws {
        let dict = try OPACKCodec.decodeDictionary(frame.payload)
        guard
            let pd = dict[.string("_pd")]?.dataValue,
            let clientPubData = try TLV8Codec.decodeTags(pd)[.publicKey]
        else { return }

        let clientPub = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: clientPubData)
        let ephPriv = Curve25519.KeyAgreement.PrivateKey()
        let ephPubData = ephPriv.publicKey.rawRepresentation
        let secret = try ephPriv.sharedSecretFromKeyAgreement(with: clientPub)
        let secretData = secret.withUnsafeBytes { Data($0) }
        let vKey = HAPCrypto.hkdfSHA512(
            ikm: secretData,
            salt: "Pair-Verify-Encrypt-Salt",
            info: "Pair-Verify-Encrypt-Info"
        )
        verifySharedSecret = secretData
        verifyKey = vKey
        verifyEphemeralPub = ephPubData
        verifyClientCurvePub = clientPubData

        let tvIDData = Data(deviceID.utf8)
        var signData = Data()
        signData.append(ephPubData)
        signData.append(tvIDData)
        signData.append(clientPubData)
        let sig = try signingKey.signature(for: signData)

        let inner = TLV8Codec.encode([
            (.identifier, tvIDData),
            (.signature, sig)
        ])
        let enc = try HAPCrypto.chaChaSeal(
            plaintext: inner,
            key: vKey,
            nonce: HAPCrypto.paddedNonce(ascii8: "PV-Msg02")
        )
        let outer = TLV8Codec.encode([
            (.state, Data([0x02])),
            (.publicKey, ephPubData),
            (.encryptedData, enc)
        ])
        try await sendPlain(.pvNext, dict: [.string("_pd"): .data(outer)])
    }

    private func handlePairVerifyM3(_ frame: CompanionFrame) async throws {
        let dict = try OPACKCodec.decodeDictionary(frame.payload)
        guard
            let pd = dict[.string("_pd")]?.dataValue,
            let enc = try TLV8Codec.decodeTags(pd)[.encryptedData],
            let vKey = verifyKey,
            let secretData = verifySharedSecret,
            let clientCurvePub = verifyClientCurvePub,
            let tvCurvePub = verifyEphemeralPub
        else { return }

        let dec = try HAPCrypto.chaChaOpen(
            combined: enc,
            key: vKey,
            nonce: HAPCrypto.paddedNonce(ascii8: "PV-Msg03")
        )
        let inner = try TLV8Codec.decodeTags(dec)
        guard
            let idData = inner[.identifier],
            let id = String(data: idData, encoding: .utf8),
            let sig = inner[.signature],
            let pubData = pairedControllers[id]
        else {
            let errTLV = TLV8Codec.encode([
                (.state, Data([0x04])),
                (.error, Data([HAPErrorCode.authentication.rawValue]))
            ])
            try await sendPlain(.pvNext, dict: [.string("_pd"): .data(errTLV)])
            return
        }

        let pub = try Curve25519.Signing.PublicKey(rawRepresentation: pubData)
        var verifyMsg = Data()
        verifyMsg.append(clientCurvePub)
        verifyMsg.append(idData)
        verifyMsg.append(tvCurvePub)
        guard pub.isValidSignature(sig, for: verifyMsg) else {
            let errTLV = TLV8Codec.encode([
                (.state, Data([0x04])),
                (.error, Data([HAPErrorCode.authentication.rawValue]))
            ])
            try await sendPlain(.pvNext, dict: [.string("_pd"): .data(errTLV)])
            return
        }

        let m4TLV = TLV8Codec.encode([(.state, Data([0x04]))])
        try await sendPlain(.pvNext, dict: [.string("_pd"): .data(m4TLV)])
        cipher = CompanionCipher.forServer(sharedSecret: secretData)
    }

    // MARK: - Encrypted Command Handling

    private func handleEncrypted(_ frame: CompanionFrame) async throws {
        guard var activeCipher = cipher else { return }
        let plain = try activeCipher.decryptFrame(frame)
        cipher = activeCipher

        let dict = try OPACKCodec.decodeDictionary(plain)
        let id = dict[.string("_i")]?.stringValue ?? ""
        let xid = dict[.string("_x")]
        let content = dict[.string("_c")]?.dictionaryValue ?? [:]
        let msgType = dict[.string("_t")]?.uint64Value ?? 0

        if msgType == 1 {
            // Event
            if id == "_hidT" {
                let x = content[.string("_cx")]?.intValue ?? 0
                let y = content[.string("_cy")]?.intValue ?? 0
                let ph = UInt32(content[.string("_tPh")]?.uint64Value ?? 0)
                recordedTouches.append((x, y, ph))
            } else if id == "_tiC", let tiData = content[.string("_tiD")]?.dataValue {
                if let info = try? Self.decodeRTIClientAction(tiData) {
                    if info.cleared { rtiClearedCount += 1 }
                    if let text = info.insertedText { receivedRTITexts.append(text) }
                }
            }
            return
        }

        receivedHandshakeIDs.append(id)
        var respContent: [OPACKValue: OPACKValue] = [:]

        switch id {
        case "_sessionStart":
            respContent[.string("_sid")] = .uint(0xBEEF)
        case "_hidC":
            if let code = content[.string("_hidC")]?.uint64Value,
               let actionRaw = content[.string("_hBtS")]?.uint64Value,
               let cmd = HidCommand(rawValue: UInt32(code)),
               let action = ButtonAction(rawValue: UInt32(actionRaw)) {
                recordedButtons.append((cmd, action))
                if cmd == .sleep && action == .press { systemStatus = .asleep }
                if cmd == .wake && action == .press { systemStatus = .awake }
            }
        case "_mcc":
            if let code = content[.string("_mcc")]?.uint64Value,
               let cmd = MediaControlCommand(rawValue: UInt32(code)) {
                recordedMediaCommands.append((
                    cmd,
                    content[.string("_skpS")]?.doubleValue,
                    content[.string("_vol")]?.doubleValue
                ))
            }
        case "FetchLaunchableApplicationsEvent":
            for (bundle, name) in installedApps {
                respContent[.string(bundle)] = .string(name)
            }
        case "_launchApp":
            if let target = content[.string("_bundleID")]?.stringValue ?? content[.string("_urlS")]?.stringValue {
                launchedTargets.append(target)
            }
        case "FetchAttentionState":
            respContent[.string("state")] = .uint(UInt64(systemStatus.rawValue))
        case "_tiStart":
            let archive = try Self.makeRTIDocumentArchive(
                sessionUUID: activeRTISessionUUID,
                prompt: activeRTIPrompt,
                currentText: "",
                isSecure: activeRTISecure
            )
            respContent[.string("_tiD")] = .data(archive)
        default:
            break
        }

        var response: [OPACKValue: OPACKValue] = [
            .string("_t"): .uint(3),
            .string("_c"): .dictionary(respContent)
        ]
        if let xid { response[.string("_x")] = xid }
        try await sendEncrypted(.dictionary(response))
    }

    private func sendPlain(_ type: CompanionFrameType, dict: [OPACKValue: OPACKValue]) async throws {
        let payload = try OPACKCodec.encode(.dictionary(dict))
        let frame = CompanionFrame(type: type, payload: payload)
        try await channel.send(try frame.encode())
    }

    private func sendEncrypted(_ value: OPACKValue) async throws {
        guard var activeCipher = cipher else { return }
        let payload = try OPACKCodec.encode(value)
        let frame = try activeCipher.encryptFrame(payload: payload)
        cipher = activeCipher
        try await channel.send(try frame.encode())
    }

    private static func makeRTIDocumentArchive(
        sessionUUID: UUID,
        prompt: String,
        currentText: String,
        isSecure: Bool
    ) throws -> Data {
        var uuidBytes = sessionUUID.uuid
        let uuidData = withUnsafeBytes(of: &uuidBytes) { Data($0) }
        let plist: [String: Any] = [
            "$version": 100000,
            "$archiver": "NSKeyedArchiver",
            "$top": ["root": ["CF$UID": 1]],
            "$objects": [
                "$null",
                [
                    "sessionUUID": ["CF$UID": 2],
                    "documentState": ["CF$UID": 3],
                    "documentTraits": ["CF$UID": 5]
                ],
                ["NS.uuidbytes": uuidData],
                ["docSt": ["CF$UID": 4]],
                ["contextBeforeInput": currentText],
                [
                    "prompt": prompt,
                    "textInputTraits": ["CF$UID": 6]
                ],
                ["secureTextEntry": isSecure]
            ]
        ]
        return try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
    }

    private static func decodeRTIClientAction(_ data: Data) throws -> (cleared: Bool, insertedText: String?) {
        let obj = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        guard let root = obj as? [String: Any], let objects = root["$objects"] as? [Any] else {
            return (false, nil)
        }
        var cleared = false
        var inserted: String?
        for item in objects {
            guard let dict = item as? [String: Any] else { continue }
            if let textToAssert = dict["textToAssert"] as? String, textToAssert.isEmpty {
                cleared = true
            }
            if let text = dict["insertionText"] as? String {
                inserted = text
            }
        }
        return (cleared, inserted)
    }
}
