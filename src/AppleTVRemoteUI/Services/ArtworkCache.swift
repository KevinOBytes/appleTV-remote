import AppKit
import Foundation

/// Bounded in-memory artwork cache (16 MB total cost limit) for Now Playing covers.
@MainActor
public final class ArtworkCache {
    public static let shared = ArtworkCache()
    private let cache = NSCache<NSData, NSImage>()

    public init(maxCostBytes: Int = 16 * 1024 * 1024) {
        cache.totalCostLimit = maxCostBytes
    }

    public func image(for data: Data?) -> NSImage? {
        guard let data, !data.isEmpty else { return nil }
        let key = data as NSData
        if let cached = cache.object(forKey: key) {
            return cached
        }
        guard let image = NSImage(data: data) else { return nil }
        cache.setObject(image, forKey: key, cost: data.count)
        return image
    }

    public func clear() {
        cache.removeAllObjects()
    }
}
