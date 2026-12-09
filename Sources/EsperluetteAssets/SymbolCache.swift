internal import AemiIO
internal import Foundation

/// Filesystem-backed cache for pre-extracted SF Symbol SVGs (`.esperluette/symbols/<cacheID>.svg`),
/// allowing macOS builds to populate the cache once and Linux/Cloudflare CI builds to read it
/// offline with zero AppKit/CoreGraphics dependency.
public struct SymbolCache: Sendable {
    public let directoryPath: String

    public init(directoryPath: String) {
        self.directoryPath = directoryPath
    }

    /// Loads every cached `<cacheID>.svg` file in ``directoryPath`` into a ``SymbolRegistry``.
    public func loadRegistry() throws -> SymbolRegistry {
        let dirURL = URL(fileURLWithPath: directoryPath)
        guard FileManager.default.fileExists(atPath: dirURL.path) else {
            return SymbolRegistry()
        }
        let files = try FileManager.default.contentsOfDirectory(at: dirURL, includingPropertiesForKeys: nil)
        var registry = SymbolRegistry()
        for url in files where url.pathExtension == "svg" {
            let stem = url.deletingPathExtension().lastPathComponent
            if let key = parseCacheID(stem) {
                let svg = try String(contentsOf: url, encoding: .utf8)
                registry.register(key, svg: svg)
            }
        }
        return registry
    }

    /// Atomically persists an extracted SVG for `key` into ``directoryPath``.
    public func save(_ svg: String, for key: SymbolKey) throws {
        let dirURL = URL(fileURLWithPath: directoryPath)
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
        let target = dirURL.appendingPathComponent("\(key.cacheID).svg")
        try AtomicFile.replace(at: target.path, with: Array(svg.utf8))
    }

    private func parseCacheID(_ stem: String) -> SymbolKey? {
        let parts = stem.split(separator: "-")
        guard parts.count >= 3 else { return nil }
        let scale = String(parts[parts.count - 1])
        let weight = String(parts[parts.count - 2])
        let name = parts[0 ..< (parts.count - 2)].joined(separator: "-")
        guard !name.isEmpty else { return nil }
        return SymbolKey(name, weight: weight, scale: scale)
    }
}
