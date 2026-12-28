import Foundation

/// Minimal RTSP/1.0 codec supporting AirPlay 2 `application/x-apple-binary-plist` payloads.
public struct RTSPMessage: Equatable, Sendable {
    public let statusCode: Int
    public let headers: [String: String]
    public let body: Data

    public init(statusCode: Int, headers: [String: String] = [:], body: Data = Data()) {
        self.statusCode = statusCode
        self.headers = headers
        self.body = body
    }

    /// Decodes body as a binary/XML property list dictionary when present.
    public func binaryPlistBody() throws -> [String: Any] {
        guard !body.isEmpty else { return [:] }
        let raw = try PropertyListSerialization.propertyList(from: body, options: [], format: nil)
        guard let dict = raw as? [String: Any] else {
            throw AppleTVError.codecError(message: "Expected dictionary plist in RTSP response")
        }
        return dict
    }

    /// Encodes an RTSP/1.0 request with optional binary plist body.
    public static func encodeRequest(
        method: String,
        uri: String,
        cseq: Int,
        headers: [String: String] = [:],
        plistBody: [String: Any]? = nil
    ) throws -> Data {
        var bodyData = Data()
        var mergedHeaders = headers
        mergedHeaders["CSeq"] = "\(cseq)"
        if mergedHeaders["User-Agent"] == nil {
            mergedHeaders["User-Agent"] = "AppleTVRemote/0.1"
        }
        if let plistBody {
            bodyData = try PropertyListSerialization.data(
                fromPropertyList: plistBody,
                format: .binary,
                options: 0
            )
            mergedHeaders["Content-Type"] = "application/x-apple-binary-plist"
            mergedHeaders["Content-Length"] = "\(bodyData.count)"
        }

        var raw = "\(method) \(uri) RTSP/1.0\r\n"
        for (k, v) in mergedHeaders.sorted(by: { $0.key < $1.key }) {
            raw += "\(k): \(v)\r\n"
        }
        raw += "\r\n"
        var out = Data(raw.utf8)
        out.append(bodyData)
        return out
    }

    /// Parses a complete RTSP/1.0 response buffer if available.
    public static func parseResponse(from data: Data) throws -> RTSPMessage? {
        let separator = Data("\r\n\r\n".utf8)
        guard let range = data.range(of: separator) else { return nil }
        guard let headerText = String(data: data[data.startIndex..<range.lowerBound], encoding: .utf8) else {
            throw AppleTVError.codecError(message: "Invalid RTSP header encoding")
        }
        let lines = headerText.components(separatedBy: "\r\n")
        guard let statusLine = lines.first else {
            throw AppleTVError.codecError(message: "Empty RTSP status line")
        }
        let parts = statusLine.split(separator: " ", maxSplits: 2)
        guard parts.count >= 2, let code = Int(parts[1]) else {
            throw AppleTVError.codecError(message: "Malformed RTSP status line: \(statusLine)")
        }

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            if let colon = line.firstIndex(of: ":") {
                let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                headers[key] = value
            }
        }

        let contentLength = Int(headers["content-length"] ?? "0") ?? 0
        let bodyStart = range.upperBound
        let available = data.distance(from: bodyStart, to: data.endIndex)
        guard available >= contentLength else { return nil }
        let bodyEnd = data.index(bodyStart, offsetBy: contentLength)
        return RTSPMessage(statusCode: code, headers: headers, body: Data(data[bodyStart..<bodyEnd]))
    }
}
