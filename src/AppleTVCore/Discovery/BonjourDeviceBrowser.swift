import dnssd
import Foundation
import Network

/// Parsed Bonjour/mDNS advertisement metadata before deduplication.
public struct DiscoveredServiceRecord: Equatable, Sendable {
    public let serviceType: String
    public let serviceName: String
    public let host: String
    public let port: UInt16
    public let txtRecords: [String: String]

    public init(
        serviceType: String,
        serviceName: String,
        host: String,
        port: UInt16,
        txtRecords: [String: String]
    ) {
        self.serviceType = serviceType
        self.serviceName = serviceName
        self.host = host
        self.port = port
        self.txtRecords = txtRecords
    }

    /// Cross-service identifier linking Companion (`rpMRtID`) and AirPlay (`psi`).
    public var mediaRouteID: String? {
        let raw = txtRecords["rpMRtID"] ?? txtRecords["psi"]
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed.uppercased()
    }

    public var canonicalDeviceID: String {
        let candidates = [
            mediaRouteID,
            txtRecords["rpBA"],
            txtRecords["deviceid"],
            txtRecords["rpMac"],
            serviceName
        ]
        for candidate in candidates {
            if let value = candidate?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
                return value.uppercased()
            }
        }
        return serviceName.uppercased()
    }

    public var modelIdentifier: String? {
        txtRecords["rpMd"] ?? txtRecords["model"]
    }

    public var osVersion: String? {
        txtRecords["osvers"] ?? txtRecords["rpVr"]
    }

    /// Returns `true` strictly for Apple TV hardware models (filtering out Macs, iPads, Roku TVs, etc.).
    public var isAppleTV: Bool {
        (modelIdentifier ?? "").lowercased().hasPrefix("appletv")
    }
}

/// Pure, testable deduplication helper that merges `_companion-link._tcp` and `_airplay._tcp`
/// advertisements belonging to the same Apple TV and filters out non-Apple-TV devices.
public enum DeviceMerger {
    public static func merge(
        companionRecords: [DiscoveredServiceRecord],
        airPlayRecords: [DiscoveredServiceRecord],
        pairedDeviceIDs: Set<String> = [],
        nicknames: [String: String] = [:],
        now: Date = Date()
    ) -> [AppleTVDevice] {
        struct Entry {
            var device: AppleTVDevice
            var hasAppleTVModel: Bool
            var mediaRouteID: String?
            var macID: String?
        }

        var byID: [String: Entry] = [:]
        var routeToID: [String: String] = [:]
        var nameToID: [String: String] = [:]
        var hostToID: [String: String] = [:]

        for rec in companionRecords {
            let id = rec.canonicalDeviceID
            let isPaired = pairedDeviceIDs.contains(id)
            let device = AppleTVDevice(
                id: id,
                name: rec.serviceName,
                nickname: nicknames[id],
                modelIdentifier: rec.modelIdentifier,
                host: rec.host,
                companionPort: rec.port,
                airPlayPort: nil,
                osVersion: rec.osVersion,
                isPaired: isPaired,
                lastSeen: now
            )
            byID[id] = Entry(
                device: device,
                hasAppleTVModel: rec.isAppleTV,
                mediaRouteID: rec.mediaRouteID,
                macID: rec.txtRecords["rpBA"]?.uppercased()
            )
            if let route = rec.mediaRouteID { routeToID[route] = id }
            nameToID[rec.serviceName.lowercased()] = id
            hostToID[rec.host.lowercased()] = id
        }

        for rec in airPlayRecords {
            let matchingID: String? = {
                if let route = rec.mediaRouteID, let id = routeToID[route] { return id }
                if byID[rec.canonicalDeviceID] != nil { return rec.canonicalDeviceID }
                if let id = nameToID[rec.serviceName.lowercased()] { return id }
                if let id = hostToID[rec.host.lowercased()] { return id }
                return nil
            }()

            if let existingID = matchingID, var entry = byID[existingID] {
                entry.device.airPlayPort = rec.port
                if entry.device.modelIdentifier == nil { entry.device.modelIdentifier = rec.modelIdentifier }
                if let airPlayOS = rec.txtRecords["osvers"], !airPlayOS.isEmpty {
                    entry.device.osVersion = airPlayOS
                } else if entry.device.osVersion == nil {
                    entry.device.osVersion = rec.osVersion
                }
                if rec.isAppleTV { entry.hasAppleTVModel = true }
                byID[existingID] = entry
            } else if rec.isAppleTV {
                let id = rec.canonicalDeviceID
                byID[id] = Entry(
                    device: AppleTVDevice(
                        id: id,
                        name: rec.serviceName,
                        nickname: nicknames[id],
                        modelIdentifier: rec.modelIdentifier,
                        host: rec.host,
                        companionPort: 49152,
                        airPlayPort: rec.port,
                        osVersion: rec.osVersion,
                        isPaired: pairedDeviceIDs.contains(id),
                        lastSeen: now
                    ),
                    hasAppleTVModel: true,
                    mediaRouteID: rec.mediaRouteID,
                    macID: rec.txtRecords["deviceid"]?.uppercased()
                )
            }
        }

        // Only emit verified Apple TVs (or devices the user explicitly paired previously)
        return byID.values
            .filter { $0.hasAppleTVModel || $0.device.isPaired }
            .map(\.device)
            .sorted { lhs, rhs in
                if lhs.isPaired != rhs.isPaired { return lhs.isPaired && !rhs.isPaired }
                return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
            }
    }
}

/// Event emitted by `BonjourDeviceBrowser` including permission denial state.
public enum DiscoveryEvent: Equatable, Sendable {
    case devicesUpdated([AppleTVDevice])
    case permissionDenied
}

/// Resolves a Bonjour service endpoint (`name`, `type`, `domain`) to its real mDNS
/// hostname and TCP port using `dnssd` (`DNSServiceResolve`).
public enum BonjourServiceResolver {
    public struct ResolvedEndpoint: Equatable, Sendable {
        public let host: String
        public let port: UInt16
        public let txtRecords: [String: String]
    }

    private final class ResolveBox: @unchecked Sendable {
        private let lock = NSLock()
        private var resumed = false
        var serviceRef: DNSServiceRef?
        let continuation: CheckedContinuation<ResolvedEndpoint?, Never>

        init(continuation: CheckedContinuation<ResolvedEndpoint?, Never>) {
            self.continuation = continuation
        }

        func finish(_ result: ResolvedEndpoint?) {
            lock.lock()
            guard !resumed else {
                lock.unlock()
                return
            }
            resumed = true
            let ref = serviceRef
            serviceRef = nil
            lock.unlock()

            if let ref {
                DNSServiceRefDeallocate(ref)
            }
            continuation.resume(returning: result)
        }
    }

    public static func resolve(
        name: String,
        type: String,
        domain: String,
        timeoutSeconds: Double = 2.0
    ) async -> ResolvedEndpoint? {
        await withCheckedContinuation { continuation in
            let box = ResolveBox(continuation: continuation)
            let queue = DispatchQueue(label: "com.tkoresearch.appletv-remote.resolve")

            let callback: DNSServiceResolveReply = { _, _, _, errorCode, _, hostTarget, portBE, txtLen, txtRecord, context in
                guard let context else { return }
                let ctxBox = Unmanaged<ResolveBox>.fromOpaque(context).takeUnretainedValue()
                guard errorCode == kDNSServiceErr_NoError, let hostTarget else {
                    ctxBox.finish(nil)
                    return
                }
                let host = String(cString: hostTarget)
                let port = UInt16(bigEndian: portBE)
                let txt = BonjourServiceResolver.parseTXTRecord(bytes: txtRecord, length: Int(txtLen))
                ctxBox.finish(ResolvedEndpoint(host: host, port: port, txtRecords: txt))
            }

            var ref: DNSServiceRef?
            let status = DNSServiceResolve(
                &ref,
                0,
                0,
                name,
                type,
                domain,
                callback,
                Unmanaged.passUnretained(box).toOpaque()
            )
            guard status == kDNSServiceErr_NoError, let ref else {
                box.finish(nil)
                return
            }

            box.serviceRef = ref
            let setQ = DNSServiceSetDispatchQueue(ref, queue)
            guard setQ == kDNSServiceErr_NoError else {
                box.finish(nil)
                return
            }

            queue.asyncAfter(deadline: .now() + timeoutSeconds) {
                box.finish(nil)
            }
        }
    }

    private static func parseTXTRecord(bytes: UnsafePointer<UInt8>?, length: Int) -> [String: String] {
        guard let bytes, length > 0 else { return [:] }
        var dict: [String: String] = [:]
        var idx = 0
        while idx < length {
            let entryLen = Int(bytes[idx])
            idx += 1
            guard entryLen > 0, idx + entryLen <= length else { continue }
            let slice = UnsafeBufferPointer(start: bytes.advanced(by: idx), count: entryLen)
            idx += entryLen
            if let entry = String(bytes: slice, encoding: .utf8) {
                if let eq = entry.firstIndex(of: "=") {
                    let key = String(entry[..<eq])
                    let value = String(entry[entry.index(after: eq)...])
                    dict[key] = value
                } else {
                    dict[entry] = ""
                }
            }
        }
        return dict
    }
}

/// Bonjour/mDNS browser backed by `Network.framework` (`NWBrowser`) + `dnssd` SRV resolution.
public actor BonjourDeviceBrowser: DeviceDiscovering {
    private let queue = DispatchQueue(label: "com.tkoresearch.appletv-remote.discovery")
    private var companionBrowser: NWBrowser?
    private var airPlayBrowser: NWBrowser?
    private var companionRecords: [String: DiscoveredServiceRecord] = [:]
    private var airPlayRecords: [String: DiscoveredServiceRecord] = [:]
    private var streamContinuation: AsyncStream<[AppleTVDevice]>.Continuation?
    private var eventContinuation: AsyncStream<DiscoveryEvent>.Continuation?
    private var pairedDeviceIDs: Set<String> = []
    private var nicknames: [String: String] = [:]

    public init() {}

    public func updateMetadata(pairedDeviceIDs: Set<String>, nicknames: [String: String]) {
        self.pairedDeviceIDs = pairedDeviceIDs
        self.nicknames = nicknames
        emitSnapshot()
    }

    public func discover() async -> AsyncStream<[AppleTVDevice]> {
        let stream = AsyncStream<[AppleTVDevice]> { continuation in
            self.streamContinuation = continuation
            continuation.onTermination = { _ in
                Task { await self.stop() }
            }
        }
        startBrowsers()
        return stream
    }

    /// Rich stream that also surfaces Local Network permission denials (`-65570`).
    public func discoverEvents() -> AsyncStream<DiscoveryEvent> {
        let stream = AsyncStream<DiscoveryEvent> { continuation in
            self.eventContinuation = continuation
            continuation.onTermination = { _ in
                Task { await self.stop() }
            }
        }
        startBrowsers()
        return stream
    }

    public func stop() async {
        companionBrowser?.cancel()
        airPlayBrowser?.cancel()
        companionBrowser = nil
        airPlayBrowser = nil
        streamContinuation?.finish()
        streamContinuation = nil
        eventContinuation?.finish()
        eventContinuation = nil
    }

    private func startBrowsers() {
        companionBrowser?.cancel()
        airPlayBrowser?.cancel()

        let params = NWParameters()
        params.includePeerToPeer = false

        let companion = NWBrowser(for: .bonjourWithTXTRecord(type: "_companion-link._tcp", domain: nil), using: params)
        companion.stateUpdateHandler = { [weak self] state in
            Task { await self?.handleState(state) }
        }
        companion.browseResultsChangedHandler = { [weak self] results, _ in
            Task { await self?.handleResults(results, serviceType: "_companion-link._tcp") }
        }
        companionBrowser = companion
        companion.start(queue: queue)

        let airplay = NWBrowser(for: .bonjourWithTXTRecord(type: "_airplay._tcp", domain: nil), using: params)
        airplay.stateUpdateHandler = { [weak self] state in
            Task { await self?.handleState(state) }
        }
        airplay.browseResultsChangedHandler = { [weak self] results, _ in
            Task { await self?.handleResults(results, serviceType: "_airplay._tcp") }
        }
        airPlayBrowser = airplay
        airplay.start(queue: queue)
    }

    private func handleState(_ state: NWBrowser.State) {
        if case let .waiting(error) = state, case let .dns(code) = error, code == -65570 {
            eventContinuation?.yield(.permissionDenied)
        } else if case let .failed(error) = state, case let .dns(code) = error, code == -65570 {
            eventContinuation?.yield(.permissionDenied)
        }
    }

    private func handleResults(_ results: Set<NWBrowser.Result>, serviceType: String) async {
        // Deduplicate multiple network interfaces advertising the same service instance name
        var uniqueServices: [String: (name: String, type: String, domain: String, txt: [String: String])] = [:]
        for result in results {
            guard case let .service(name, type, domain, _) = result.endpoint else { continue }
            var txt: [String: String] = [:]
            if case let .bonjour(record) = result.metadata {
                txt = record.dictionary
            }
            let key = "\(name)|\(serviceType)"
            if uniqueServices[key] == nil {
                uniqueServices[key] = (name, type, domain, txt)
            }
        }

        // Resolve real host + ephemeral port via DNSServiceResolve in parallel
        let resolved: [String: DiscoveredServiceRecord] = await withTaskGroup(of: (String, DiscoveredServiceRecord)?.self) { group in
            for (key, item) in uniqueServices {
                group.addTask {
                    // Quick pre-filter: skip resolving services clearly identified as non-Apple-TV
                    if let model = (item.txt["rpMd"] ?? item.txt["model"]),
                       !model.lowercased().hasPrefix("appletv") {
                        return nil
                    }
                    guard let ep = await BonjourServiceResolver.resolve(
                        name: item.name,
                        type: item.type,
                        domain: item.domain
                    ) else {
                        return nil
                    }
                    let mergedTXT = item.txt.merging(ep.txtRecords) { _, newer in newer }
                    return (
                        key,
                        DiscoveredServiceRecord(
                            serviceType: serviceType,
                            serviceName: item.name,
                            host: ep.host,
                            port: ep.port,
                            txtRecords: mergedTXT
                        )
                    )
                }
            }
            var map: [String: DiscoveredServiceRecord] = [:]
            for await pair in group {
                if let (key, rec) = pair {
                    map[key] = rec
                }
            }
            return map
        }

        if serviceType == "_companion-link._tcp" {
            companionRecords = resolved
        } else {
            airPlayRecords = resolved
        }
        emitSnapshot()
    }

    private func emitSnapshot() {
        let devices = DeviceMerger.merge(
            companionRecords: Array(companionRecords.values),
            airPlayRecords: Array(airPlayRecords.values),
            pairedDeviceIDs: pairedDeviceIDs,
            nicknames: nicknames
        )
        streamContinuation?.yield(devices)
        eventContinuation?.yield(.devicesUpdated(devices))
    }
}
