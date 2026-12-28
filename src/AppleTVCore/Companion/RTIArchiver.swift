import Foundation

/// Decoded Apple TV Remote Text Input (RTI) document metadata from `_tiStarted` / `_tiD`.
public struct RTISessionPayload: Equatable, Sendable {
    public let sessionUUID: UUID
    public let prompt: String?
    public let currentText: String
    public let isSecureTextEntry: Bool

    public init(
        sessionUUID: UUID,
        prompt: String? = nil,
        currentText: String = "",
        isSecureTextEntry: Bool = false
    ) {
        self.sessionUUID = sessionUUID
        self.prompt = prompt
        self.currentText = currentText
        self.isSecureTextEntry = isSecureTextEntry
    }

    public var sessionInfo: TextInputSession {
        TextInputSession(
            prompt: prompt,
            currentText: currentText,
            isSecureTextEntry: isSecureTextEntry
        )
    }
}

/// Pure Foundation `NSKeyedArchiver` binary plist codec for Apple TV RTI payloads
/// (`_tiStarted` / `_tiD` / `_tiC`). Zero `AppKit` / `SwiftUI` dependencies.
public enum RTIArchiver {
    /// Defensively decodes an `NSKeyedArchiver` binary plist received in `_tiD`.
    public static func decodeSession(from data: Data) throws -> RTISessionPayload {
        let raw: Any
        do {
            raw = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        } catch {
            throw AppleTVError.codecError(message: "Invalid RTI binary plist")
        }
        guard
            let root = raw as? [String: Any],
            let objects = root["$objects"] as? [Any],
            let top = root["$top"] as? [String: Any]
        else {
            throw AppleTVError.codecError(message: "Malformed RTI NSKeyedArchiver structure")
        }

        let rootRef = top["root"] ?? top["documentState"]
        let rootObj = resolve(rootRef, in: objects) as? [String: Any] ?? [:]

        let uuid = extractUUID(from: rootObj["sessionUUID"], objects: objects) ?? UUID()
        var currentText = ""
        var prompt: String?
        var isSecure = false

        if let docState = resolve(rootObj["documentState"], in: objects) as? [String: Any] {
            if let innerDoc = resolve(docState["docSt"], in: objects) as? [String: Any] {
                if let before = resolve(innerDoc["contextBeforeInput"], in: objects) as? String {
                    currentText = before
                }
            } else if let before = resolve(docState["contextBeforeInput"], in: objects) as? String {
                currentText = before
            }
        }

        if let docTraits = resolve(rootObj["documentTraits"], in: objects) as? [String: Any] {
            if let p = resolve(docTraits["prompt"], in: objects) as? String, !p.isEmpty {
                prompt = p
            } else if let title = resolve(docTraits["title"], in: objects) as? String, !title.isEmpty {
                prompt = title
            }
            if let textTraits = resolve(docTraits["textInputTraits"], in: objects) as? [String: Any] {
                if let sec = resolve(textTraits["secureTextEntry"], in: objects) as? Bool {
                    isSecure = sec
                } else if let secNum = resolve(textTraits["secureTextEntry"], in: objects) as? Int {
                    isSecure = secNum != 0
                }
            }
        }

        return RTISessionPayload(
            sessionUUID: uuid,
            prompt: prompt,
            currentText: currentText,
            isSecureTextEntry: isSecure
        )
    }

    /// Encodes an RTI `_tiC` action that clears the currently focused text field (`textToAssert = ""`).
    public static func encodeClearText(sessionUUID: UUID) throws -> Data {
        let uuidBytes = uuidData(sessionUUID)
        let plist: [String: Any] = [
            "$version": 100000,
            "$archiver": "NSKeyedArchiver",
            "$top": ["root": ["CF$UID": 1]],
            "$objects": [
                "$null",
                [
                    "sessionUUID": ["CF$UID": 2],
                    "textOperations": ["CF$UID": 3],
                    "$class": ["CF$UID": 5]
                ],
                [
                    "NS.uuidbytes": uuidBytes,
                    "$class": ["CF$UID": 6]
                ],
                [
                    "textToAssert": "",
                    "keyboardOutput": ["CF$UID": 4],
                    "$class": ["CF$UID": 7]
                ],
                [
                    "$class": ["CF$UID": 8]
                ],
                classEntry("RTIDataPayload"),
                classEntry("NSUUID"),
                classEntry("RTITextOperations"),
                classEntry("TIKeyboardOutput")
            ]
        ]
        return try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
    }

    /// Encodes an RTI `_tiC` action that inserts text into the focused field.
    public static func encodeInsertText(sessionUUID: UUID, text: String) throws -> Data {
        let uuidBytes = uuidData(sessionUUID)
        let plist: [String: Any] = [
            "$version": 100000,
            "$archiver": "NSKeyedArchiver",
            "$top": ["root": ["CF$UID": 1]],
            "$objects": [
                "$null",
                [
                    "sessionUUID": ["CF$UID": 2],
                    "textOperations": ["CF$UID": 3],
                    "$class": ["CF$UID": 5]
                ],
                [
                    "NS.uuidbytes": uuidBytes,
                    "$class": ["CF$UID": 6]
                ],
                [
                    "keyboardOutput": ["CF$UID": 4],
                    "$class": ["CF$UID": 7]
                ],
                [
                    "insertionText": text,
                    "$class": ["CF$UID": 8]
                ],
                classEntry("RTIDataPayload"),
                classEntry("NSUUID"),
                classEntry("RTITextOperations"),
                classEntry("TIKeyboardOutput")
            ]
        ]
        return try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
    }

    // MARK: - Helpers

    private static func classEntry(_ name: String) -> [String: Any] {
        ["$classname": name, "$classes": [name, "NSObject"]]
    }

    private static func uuidData(_ uuid: UUID) -> Data {
        var raw = uuid.uuid
        return withUnsafeBytes(of: &raw) { Data($0) }
    }

    private static func resolve(_ value: Any?, in objects: [Any]) -> Any? {
        guard let value else { return nil }
        if let dict = value as? [String: Any], let idx = dict["CF$UID"] as? Int, idx >= 0, idx < objects.count {
            let resolved = objects[idx]
            if let str = resolved as? String, str == "$null" { return nil }
            return resolved
        }
        return value
    }

    private static func extractUUID(from value: Any?, objects: [Any]) -> UUID? {
        guard let obj = resolve(value, in: objects) as? [String: Any] else { return nil }
        guard let data = resolve(obj["NS.uuidbytes"], in: objects) as? Data, data.count == 16 else {
            return nil
        }
        let b = [UInt8](data)
        return UUID(uuid: (
            b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
            b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]
        ))
    }
}

/// Sanitizes desktop clipboard strings before streaming them to single-line tvOS text fields.
public enum ClipboardSanitizer {
    public static func sanitize(_ raw: String, singleLine: Bool = true) -> String {
        guard singleLine else { return raw }
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
        return normalized.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
