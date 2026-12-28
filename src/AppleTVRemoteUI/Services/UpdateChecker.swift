import Foundation

/// Result of an opt-in GitHub Releases version check.
public struct UpdateInfo: Equatable, Sendable {
    public let version: String
    public let releaseURL: URL
    public let isNewer: Bool

    public init(version: String, releaseURL: URL, isNewer: Bool) {
        self.version = version
        self.releaseURL = releaseURL
        self.isNewer = isNewer
    }
}

/// Unobtrusive, opt-in release checker. Never sends device telemetry and never runs
/// automatically unless the user enables it in Settings.
public enum UpdateChecker {
    public static let defaultRepo = "KevinOBytes/appleTV-remote"

    public static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let lhs = numericComponents(candidate)
        let rhs = numericComponents(current)
        let maxCount = max(lhs.count, rhs.count)
        for i in 0..<maxCount {
            let a = i < lhs.count ? lhs[i] : 0
            let b = i < rhs.count ? rhs[i] : 0
            if a != b { return a > b }
        }
        return false
    }

    public static func checkLatest(
        currentVersion: String,
        repo: String = defaultRepo,
        fetch: @Sendable (URL) async throws -> Data = { url in
            let (data, _) = try await URLSession.shared.data(from: url)
            return data
        }
    ) async -> UpdateInfo? {
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else {
            return nil
        }
        guard
            let data = try? await fetch(url),
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let tag = json["tag_name"] as? String,
            let html = json["html_url"] as? String,
            let releaseURL = URL(string: html)
        else {
            return nil
        }
        let cleaned = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        return UpdateInfo(
            version: cleaned,
            releaseURL: releaseURL,
            isNewer: isVersion(cleaned, newerThan: currentVersion)
        )
    }

    private static func numericComponents(_ version: String) -> [Int] {
        let clean = version.hasPrefix("v") ? String(version.dropFirst()) : version
        return clean.split(separator: ".").map { Int($0.prefix(while: { $0.isNumber })) ?? 0 }
    }
}
