internal import AemiDigest
internal import AemiIO
public import EsperluetteSVG
internal import Foundation
internal import Synchronization

/// Hit/miss counters reported for content-addressed incremental build caches.
public struct BuildCacheStats: Sendable, Hashable {
    public let hits: Int
    public let misses: Int

    public static let zero = Self(hits: 0, misses: 0)

    public init(hits: Int, misses: Int) {
        self.hits = hits
        self.misses = misses
    }
}

/// Content-addressed, atomic on-disk cache shared across incremental ``SiteBuilder`` runs
/// (persisting expensive SVG curve optimization, transcoded image variants, and derived build artifacts).
public final class PersistentBuildCache: Sendable {
    private struct Counters: Sendable {
        var hits = 0
        var misses = 0
    }

    public let directory: String
    private let counters = Mutex<Counters>(Counters())

    public init(directory: String) {
        self.directory = directory
    }

    public func stats() -> BuildCacheStats {
        counters.withLock { BuildCacheStats(hits: $0.hits, misses: $0.misses) }
    }

    public func get(namespace: String, key: String) -> [UInt8]? {
        let path = entryPath(namespace: namespace, key: key)
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            counters.withLock { $0.misses += 1 }
            return nil
        }
        counters.withLock { $0.hits += 1 }
        return Array(data)
    }

    public func set(namespace: String, key: String, value: [UInt8]) {
        let path = entryPath(namespace: namespace, key: key)
        let dir = URL(fileURLWithPath: path).deletingLastPathComponent().path
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? AtomicFile.replace(at: path, with: value)
    }

    public func getString(namespace: String, key: String) -> String? {
        get(namespace: namespace, key: key).map { String(decoding: $0, as: UTF8.self) }
    }

    public func setString(namespace: String, key: String, value: String) {
        set(namespace: namespace, key: key, value: Array(value.utf8))
    }

    /// Creates an ``SVGOptimizationCache`` backed by this persistent disk cache, keyed by
    /// preset name and content SHA-256 so previously optimized inline SVGs skip curve reduction.
    public func makeSVGCache(preset: SVGOptimizePreset) -> SVGOptimizationCache {
        let ns = "svg-\(preset.rawValue)"
        return SVGOptimizationCache(
            backingLookup: { [self] svg in
                self.getString(namespace: ns, key: svg)
            },
            backingStore: { [self] svg, optimized in
                self.setString(namespace: ns, key: svg, value: optimized)
            }
        )
    }

    private func entryPath(namespace: String, key: String) -> String {
        let safeNS = String(
            namespace.map { ch in
                (ch.isASCII && (ch.isLetter || ch.isNumber || ch == "-" || ch == "_")) ? ch : "_"
            }
        )
        let hex = ContentDigest.sha256Hex(Array(key.utf8))
        return "\(directory)/v1/\(safeNS)/\(hex).bin"
    }
}
