import Foundation
import OSLog

/// Full Swift 6 actor implementing the Apple TV Companion Link client session:
/// - Fast Pair-Verify reconnect (`<200ms` target) & interactive SRP-6a Pair-Setup (M1–M6)
/// - Encrypted `E_OPACK` (`0x08`) framing with XID request/response routing
/// - Post-auth handshake (`_systemInfo`, `_touchStart`, `_sessionStart`, `TVRCSessionStart`, `_tiStart`, `_interest`)
/// - Complete `_hidC`, `_hidT`, `_mcc`, RTI `_ti*`, `FetchLaunchableApplicationsEvent`, `_launchApp`, `FetchAttentionState`
/// - Bounded exponential backoff helper & clean cancellation/teardown
public actor CompanionClient: AppleTVSession {
    private static let logger = Logger(subsystem: "com.tkoresearch.appletv-remote", category: "Companion")
    private static let touchpadSize = 1000.0

    public nonisolated let events: AsyncStream<RemoteEvent>
    private let eventContinuation: AsyncStream<RemoteEvent>.Continuation

    private let transportFactory: @Sendable () -> any TransportChannel
    private let credentialStore: any CredentialStoring
    private let controllerName: String

    private var channel: (any TransportChannel)?
    private var decoder = CompanionFrameDecoder()
    private var cipher: CompanionCipher?
    private var readTask: Task<Void, Never>?
    private var nextXID: UInt32 = UInt32.random(in: 1...50_000)
    private var pendingRequests: [UInt32: CheckedContinuation<[OPACKValue: OPACKValue], Error>] = [:]
    private var pendingAuthContinuation: CheckedContinuation<CompanionFrame, Error>?
    private var activePairSetup: PairSetupClient?
    private var activeDevice: AppleTVDevice?
    private var sessionID: UInt64 = 0
    private var touchBaseNanos: UInt64 = 0
    private var activeRTISession: RTISessionPayload?
    private var isAuthenticated = false

    public init(
        credentialStore: any CredentialStoring = KeychainCredentialStore(),
        transportFactory: @escaping @Sendable () -> any TransportChannel = { NWTransportChannel() },
        controllerName: String = "AppleTV Remote"
    ) {
        self.credentialStore = credentialStore
        self.transportFactory = transportFactory
        self.controllerName = controllerName

        var continuation: AsyncStream<RemoteEvent>.Continuation!
        self.events = AsyncStream<RemoteEvent> { cont in
            continuation = cont
        }
        self.eventContinuation = continuation
    }

    // MARK: - Connection & Pairing

    public func connect(to device: AppleTVDevice) async throws {
        await disconnect(emitState: false)
        activeDevice = device
        emit(.connectionStateChanged(.connecting(deviceID: device.id)))

        let transport = transportFactory()
        channel = transport
        decoder = CompanionFrameDecoder()
        cipher = nil
        isAuthenticated = false

        do {
            try await transport.connect(host: device.host, port: device.companionPort)
        } catch let error as AppleTVError {
            emit(.connectionStateChanged(error == .localNetworkPermissionDenied ? .permissionDenied : .disconnected(reason: "\(error)")))
            throw error
        } catch {
            emit(.connectionStateChanged(.disconnected(reason: error.localizedDescription)))
            throw AppleTVError.connectionFailed(message: error.localizedDescription)
        }

        if let creds = try credentialStore.loadCredentials(for: device.id) {
            try await performPairVerify(credentials: creds, device: device)
        } else {
            try await beginPairSetup(device: device)
        }
    }

    /// Completes Pair-Setup M3–M6 using the 4-digit PIN displayed on the Apple TV,
    /// saves credentials to Keychain, then immediately performs Pair-Verify + handshake.
    public func submitPairingPIN(_ pin: String) async throws {
        guard let device = activeDevice, let setup = activePairSetup else {
            throw AppleTVError.pairingCancelled
        }
        let cleanPIN = pin.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanPIN.isEmpty else {
            throw AppleTVError.invalidPIN
        }
        emit(.connectionStateChanged(.pairing(deviceID: device.id, state: .verifyingPIN)))

        do {
            try await sendRawFrame(setup.makeM3Frame(pin: cleanPIN))
            let m4 = try await receiveNextFrameDirect()
            let m5 = try setup.processM4AndMakeM5(pin: cleanPIN, m4)
            try await sendRawFrame(m5)
            let m6 = try await receiveNextFrameDirect()
            let creds = try setup.processM6(m6, localDeviceID: device.id)
            try credentialStore.saveCredentials(creds)
            activePairSetup = nil
            emit(.connectionStateChanged(.pairing(deviceID: device.id, state: .succeeded)))

            // Re-establish clean verified encrypted channel immediately after pairing
            try await performPairVerify(credentials: creds, device: device)
        } catch AppleTVError.invalidPIN {
            emit(.connectionStateChanged(.pairing(deviceID: device.id, state: .failed(message: "That code didn't match. Please try again."))))
            // Restart M1→M2 so the next retry has a fresh SRP challenge
            do {
                try await beginPairSetup(device: device)
            } catch {
                // Keep invalidPIN as the primary user-facing error
            }
            throw AppleTVError.invalidPIN
        } catch {
            emit(.connectionStateChanged(.pairing(deviceID: device.id, state: .failed(message: "Pairing failed. Please try again."))))
            throw error
        }
    }

    public func disconnect() async {
        await disconnect(emitState: true)
    }

    private func disconnect(emitState: Bool) async {
        if isAuthenticated {
            // Best-effort graceful session stop
            _ = try? await sendRequest("_sessionStop", content: [
                .string("_srvT"): .string("com.apple.tvremoteservices"),
                .string("_sid"): .uint(sessionID)
            ], timeoutSeconds: 0.5)
        }

        readTask?.cancel()
        readTask = nil
        isAuthenticated = false
        cipher = nil
        activePairSetup = nil
        activeRTISession = nil

        let pending = pendingRequests
        pendingRequests.removeAll()
        for (_, cont) in pending {
            cont.resume(throwing: AppleTVError.notConnected)
        }

        if let authCont = pendingAuthContinuation {
            pendingAuthContinuation = nil
            authCont.resume(throwing: AppleTVError.notConnected)
        }

        if let chan = channel {
            channel = nil
            await chan.close()
        }

        if emitState {
            emit(.connectionStateChanged(.disconnected(reason: nil)))
        }
    }

    // MARK: - Remote Control Commands

    public func sendButton(_ command: HidCommand, action: ButtonAction) async throws {
        try ensureAuthenticated()
        _ = try await sendRequest("_hidC", content: [
            .string("_hBtS"): .uint(UInt64(action.rawValue)),
            .string("_hidC"): .uint(UInt64(command.rawValue))
        ])
    }

    public func sendTouch(_ point: TouchPoint) async throws {
        try ensureAuthenticated()
        let elapsed = DispatchTime.now().uptimeNanoseconds &- touchBaseNanos
        let cx = UInt64((point.x * Self.touchpadSize).rounded())
        let cy = UInt64((point.y * Self.touchpadSize).rounded())
        try await sendEvent("_hidT", content: [
            .string("_ns"): .uint(elapsed),
            .string("_tFg"): .uint(1),
            .string("_cx"): .uint(min(cx, 1000)),
            .string("_cy"): .uint(min(cy, 1000)),
            .string("_tPh"): .uint(UInt64(point.phase.rawValue))
        ])
    }

    public func sendSwipe(
        from start: (x: Double, y: Double),
        to end: (x: Double, y: Double),
        steps: Int = 6,
        stepDelayMs: UInt64 = 16
    ) async throws {
        let clampedSteps = max(steps, 1)
        try await sendTouch(TouchPoint(x: start.x, y: start.y, phase: .press))
        for i in 1...clampedSteps {
            let t = Double(i) / Double(clampedSteps)
            let x = start.x + (end.x - start.x) * t
            let y = start.y + (end.y - start.y) * t
            try await sendTouch(TouchPoint(x: x, y: y, phase: .hold))
            if stepDelayMs > 0 {
                try await Task.sleep(nanoseconds: stepDelayMs * 1_000_000)
            }
        }
        try await sendTouch(TouchPoint(x: end.x, y: end.y, phase: .release))
    }

    public func sendMediaControl(
        _ command: MediaControlCommand,
        skipSeconds: Double? = nil,
        volume: Double? = nil
    ) async throws {
        try ensureAuthenticated()
        var content: [OPACKValue: OPACKValue] = [
            .string("_mcc"): .uint(UInt64(command.rawValue))
        ]
        if let skipSeconds {
            content[.string("_skpS")] = .float64(skipSeconds)
        }
        if let volume {
            content[.string("_vol")] = .float64(min(max(volume, 0.0), 1.0))
        }
        _ = try await sendRequest("_mcc", content: content)
    }

    public func sendText(_ text: String, submit: Bool = false) async throws {
        try ensureAuthenticated()
        let sessionUUID = activeRTISession?.sessionUUID ?? UUID()
        let sanitized = ClipboardSanitizer.sanitize(text, singleLine: true)
        if !sanitized.isEmpty {
            let payload = try RTIArchiver.encodeInsertText(sessionUUID: sessionUUID, text: sanitized)
            try await sendEvent("_tiC", content: [
                .string("_tiV"): .uint(1),
                .string("_tiD"): .data(payload)
            ])
        }
        if submit {
            try await sendButton(.select, action: .press)
            try await sendButton(.select, action: .release)
        }
    }

    public func clearText() async throws {
        try ensureAuthenticated()
        let sessionUUID = activeRTISession?.sessionUUID ?? UUID()
        let payload = try RTIArchiver.encodeClearText(sessionUUID: sessionUUID)
        try await sendEvent("_tiC", content: [
            .string("_tiV"): .uint(1),
            .string("_tiD"): .data(payload)
        ])
    }

    public func fetchApps() async throws -> [InstalledApp] {
        try ensureAuthenticated()
        let resp = try await sendRequest("FetchLaunchableApplicationsEvent", content: [:])
        let content = resp[.string("_c")]?.dictionaryValue ?? [:]
        var apps: [InstalledApp] = []
        for (k, v) in content {
            if let bundleID = k.stringValue, let name = v.stringValue, !bundleID.isEmpty {
                apps.append(InstalledApp(bundleID: bundleID, name: name))
            }
        }
        apps.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        emit(.appsUpdated(apps))
        return apps
    }

    public func launchApp(bundleID: String) async throws {
        try ensureAuthenticated()
        let key = bundleID.contains("://") ? "_urlS" : "_bundleID"
        _ = try await sendRequest("_launchApp", content: [
            .string(key): .string(bundleID)
        ])
    }

    public func fetchSystemStatus() async throws -> SystemStatus {
        try ensureAuthenticated()
        let resp = try await sendRequest("FetchAttentionState", content: [:])
        if let raw = resp[.string("_c")]?["state"]?.uint64Value,
           let status = SystemStatus(rawValue: UInt8(raw)) {
            return status
        }
        return .unknown
    }

    public func wake() async throws {
        try await sendButton(.wake, action: .press)
        try await sendButton(.wake, action: .release)
    }

    public func sleep() async throws {
        try await sendButton(.sleep, action: .press)
        try await sendButton(.sleep, action: .release)
    }

    // MARK: - Reconnect Backoff Helper

    /// Computes bounded exponential backoff (`0.5s → 1s → 2s → 4s → 8s`) with deterministic cap.
    public static func reconnectDelaySeconds(attempt: Int) -> Double {
        let clamped = max(0, min(attempt, 5))
        return min(0.5 * pow(2.0, Double(clamped)), 8.0)
    }

    // MARK: - Pairing & Post-Auth Handshake Internals

    private func beginPairSetup(device: AppleTVDevice) async throws {
        emit(.connectionStateChanged(.pairing(deviceID: device.id, state: .requestingPIN)))
        let setup = PairSetupClient(controllerName: controllerName)
        activePairSetup = setup
        try await sendRawFrame(setup.makeM1Frame())
        let m2 = try await receiveNextFrameDirect()
        try setup.processM2(m2)
        emit(.connectionStateChanged(.pairing(deviceID: device.id, state: .awaitingUserPIN)))
    }

    private func performPairVerify(credentials: PairingCredentials, device: AppleTVDevice) async throws {
        let verifier = PairVerifyClient(credentials: credentials)
        try await sendRawFrame(verifier.makeM1Frame())
        let m2 = try await receiveNextFrameDirect()
        let m3 = try verifier.processM2AndMakeM3(m2)
        try await sendRawFrame(m3)
        let m4 = try await receiveNextFrameDirect()
        cipher = try verifier.processM4(m4)
        isAuthenticated = true
        touchBaseNanos = DispatchTime.now().uptimeNanoseconds

        startReadLoop()
        try await performPostAuthHandshake(credentials: credentials, device: device)
        emit(.connectionStateChanged(.connected(deviceID: device.id)))
    }

    private func performPostAuthHandshake(credentials: PairingCredentials, device: AppleTVDevice) async throws {
        let strippedID = device.id.replacingOccurrences(of: ":", with: "").lowercased()
        _ = try await sendRequest("_systemInfo", content: [
            .string("_bf"): .uint(0),
            .string("_cf"): .uint(512),
            .string("_clFl"): .uint(128),
            .string("_i"): .string(strippedID),
            .string("_idsID"): .string(credentials.controllerID),
            .string("_pubID"): .string(device.id),
            .string("_sf"): .uint(256),
            .string("_sv"): .string("170.18"),
            .string("model"): .string("Mac"),
            .string("name"): .string(controllerName)
        ])

        _ = try? await sendRequest("_touchStart", content: [
            .string("_height"): .float64(Self.touchpadSize),
            .string("_tFl"): .uint(0),
            .string("_width"): .float64(Self.touchpadSize)
        ])

        let localSID = UInt64(UInt32.random(in: 1...UInt32.max))
        if let sessResp = try? await sendRequest("_sessionStart", content: [
            .string("_srvT"): .string("com.apple.tvremoteservices"),
            .string("_sid"): .uint(localSID)
        ]) {
            let remoteSID = sessResp[.string("_c")]?["_sid"]?.uint64Value ?? 0
            sessionID = (remoteSID << 32) | localSID
        }

        _ = try? await sendRequest("TVRCSessionStart", content: [
            .string("ProtocolVersionKey"): .string("1.2")
        ])

        if let tiResp = try? await sendRequest("_tiStart", content: [:]),
           let tiData = tiResp[.string("_c")]?["_tiD"]?.dataValue,
           let parsed = try? RTIArchiver.decodeSession(from: tiData) {
            activeRTISession = parsed
        }

        try? await sendEvent("_interest", content: [
            .string("_regEvents"): .array([.string("_iMC")])
        ])
    }

    // MARK: - Transport & Read Loop

    private func ensureAuthenticated() throws {
        guard isAuthenticated, cipher != nil, channel != nil else {
            throw AppleTVError.notConnected
        }
    }

    private func sendRawFrame(_ frame: CompanionFrame) async throws {
        guard let channel else { throw AppleTVError.notConnected }
        try await channel.send(try frame.encode())
    }

    private func sendEvent(_ identifier: String, content: [OPACKValue: OPACKValue]) async throws {
        guard var activeCipher = cipher, let channel else { throw AppleTVError.notConnected }
        let message: OPACKValue = .dictionary([
            .string("_i"): .string(identifier),
            .string("_t"): .uint(1),
            .string("_c"): .dictionary(content)
        ])
        let encoded = try OPACKCodec.encode(message)
        let frame = try activeCipher.encryptFrame(payload: encoded)
        cipher = activeCipher
        try await channel.send(try frame.encode())
    }

    @discardableResult
    private func sendRequest(
        _ identifier: String,
        content: [OPACKValue: OPACKValue],
        timeoutSeconds: Double = 5.0
    ) async throws -> [OPACKValue: OPACKValue] {
        guard var activeCipher = cipher, let channel else { throw AppleTVError.notConnected }
        let xid = nextXID
        nextXID &+= 1
        if nextXID == 0 { nextXID = 1 }

        let message: OPACKValue = .dictionary([
            .string("_i"): .string(identifier),
            .string("_t"): .uint(2),
            .string("_x"): .uint(UInt64(xid)),
            .string("_c"): .dictionary(content)
        ])
        let encoded = try OPACKCodec.encode(message)
        let frame = try activeCipher.encryptFrame(payload: encoded)
        cipher = activeCipher

        return try await withCheckedThrowingContinuation { continuation in
            pendingRequests[xid] = continuation
            Task {
                do {
                    try await channel.send(try frame.encode())
                } catch {
                    self.failRequest(xid: xid, error: error)
                    return
                }
                try? await Task.sleep(nanoseconds: UInt64(timeoutSeconds * 1_000_000_000))
                self.failRequest(xid: xid, error: AppleTVError.timeout)
            }
        }
    }

    private func failRequest(xid: UInt32, error: Error) {
        if let cont = pendingRequests.removeValue(forKey: xid) {
            cont.resume(throwing: error)
        }
    }

    private func receiveNextFrameDirect() async throws -> CompanionFrame {
        guard let channel else { throw AppleTVError.notConnected }
        while true {
            if let frame = try decoder.nextFrame() {
                return frame
            }
            let chunk = try await channel.receive(maxLength: 65_536)
            decoder.append(chunk)
        }
    }

    private func startReadLoop() {
        readTask?.cancel()
        readTask = Task { [weak self] in
            await self?.runReadLoop()
        }
    }

    private func runReadLoop() async {
        while !Task.isCancelled {
            guard let channel else { break }
            do {
                let chunk = try await channel.receive(maxLength: 65_536)
                decoder.append(chunk)
                for frame in try decoder.drainFrames() {
                    try await handleIncomingFrame(frame)
                }
            } catch {
                if !Task.isCancelled {
                    Self.logger.debug("Companion read loop ended: \(String(describing: error), privacy: .public)")
                    await disconnect(emitState: true)
                }
                break
            }
        }
    }

    private func handleIncomingFrame(_ frame: CompanionFrame) async throws {
        guard frame.type == .eOpack, var activeCipher = cipher else { return }
        let plain = try activeCipher.decryptFrame(frame)
        cipher = activeCipher

        let dict = try OPACKCodec.decodeDictionary(plain)
        let msgType = dict[.string("_t")]?.uint64Value ?? 0

        if msgType == 3, let rawXID = dict[.string("_x")]?.uint64Value {
            let xid = UInt32(truncatingIfNeeded: rawXID)
            if let cont = pendingRequests.removeValue(forKey: xid) {
                cont.resume(returning: dict)
            }
        } else if msgType == 1, let eventID = dict[.string("_i")]?.stringValue {
            handleServerEvent(id: eventID, content: dict[.string("_c")]?.dictionaryValue ?? [:])
        }
    }

    private func handleServerEvent(id: String, content: [OPACKValue: OPACKValue]) {
        switch id {
        case "_tiStarted":
            if let tiData = content[.string("_tiD")]?.dataValue,
               let parsed = try? RTIArchiver.decodeSession(from: tiData) {
                activeRTISession = parsed
                emit(.textInputStarted(parsed.sessionInfo))
            }
        case "_tiD":
            if let tiData = content[.string("_tiD")]?.dataValue,
               let parsed = try? RTIArchiver.decodeSession(from: tiData) {
                activeRTISession = parsed
                emit(.textInputUpdated(parsed.sessionInfo))
            }
        case "_tiStopped":
            activeRTISession = nil
            emit(.textInputStopped)
        default:
            break
        }
    }

    private func emit(_ event: RemoteEvent) {
        eventContinuation.yield(event)
    }
}
