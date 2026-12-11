internal import AemiJSON
internal import Foundation

/// Classification of file changes observed by `esperluette dev`.
public enum DevChangeKind: Sendable, Hashable {
    /// No watched files changed.
    case none
    /// Only content, Markdown, JSON data, or static assets changed — can re-run the cached debug
    /// binary directly without invoking `swift build`.
    case contentOnly
    /// Swift sources, `Package.swift`, `Package.resolved`, plugins, or `.xcstrings` catalogs
    /// changed — requires recompilation via `swift build`.
    case swiftSources
}

/// Classifies filesystem snapshot diffs for `esperluette dev` so content/asset edits skip
/// Swift recompilation and regenerate in sub-second time.
public enum DevWatchClassifier {
    public static let swiftWatchedPaths: [String] = [
        "Sources", "Plugins", "Package.swift", "Package.resolved"
    ]

    public static let contentWatchedPaths: [String] = [
        "content", "assets", "_posts", "public", "data", "_data", "_redirects"
    ]

    public static var defaultWatchedPaths: [String] {
        swiftWatchedPaths + contentWatchedPaths
    }

    /// Relative manifest written by `SiteCLIRunner` recording repository-relative paths declared by
    /// registered ``SiteStore`` providers so `esperluette dev` watches custom folders automatically.
    public static let storeManifestRelativePath = ".esperluette/watch-paths.json"

    /// Persists deduplicated store `watchedPaths` into `.esperluette/watch-paths.json` via `AemiJSON`.
    public static func writeStoreWatchedPaths(_ paths: [String], rootDirectory: String) {
        let unique = Array(Set(paths.filter { !$0.isEmpty })).sorted()
        let url = URL(fileURLWithPath: rootDirectory).appendingPathComponent(storeManifestRelativePath)
        var encoder = AemiJSON.JSONEncoder()
        encoder.options.keyOrder = .sorted
        guard let bytes = try? encoder.encodeToBytes(unique) else { return }
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? Data(bytes).write(to: url, options: .atomic)
    }

    /// Returns `defaultWatchedPaths` merged with any store-declared paths persisted in
    /// `.esperluette/watch-paths.json`.
    public static func resolvedWatchedPaths(rootDirectory: String) -> [String] {
        let url = URL(fileURLWithPath: rootDirectory).appendingPathComponent(storeManifestRelativePath)
        var merged = defaultWatchedPaths
        var seen = Set(merged)
        if let data = try? Data(contentsOf: url),
            let extra = try? AemiJSON.JSONDecoder().decode([String].self, from: data)
        {
            for path in extra where !path.isEmpty && seen.insert(path).inserted {
                merged.append(path)
            }
        }
        return merged
    }

    public static func classify(
        previous: [String: Double],
        current: [String: Double]
    ) -> DevChangeKind {
        var changedPaths: [String] = []
        for (path, mtime) in current where previous[path] != mtime {
            changedPaths.append(path)
        }
        for path in previous.keys where current[path] == nil {
            changedPaths.append(path)
        }
        guard !changedPaths.isEmpty else { return .none }
        for path in changedPaths where requiresSwiftRebuild(path) {
            return .swiftSources
        }
        return .contentOnly
    }

    public static func requiresSwiftRebuild(_ path: String) -> Bool {
        let normalized = path.hasPrefix("./") ? String(path.dropFirst(2)) : path
        if normalized.hasSuffix(".swift") || normalized.hasSuffix(".xcstrings") { return true }
        if normalized == "Package.swift" || normalized == "Package.resolved" { return true }
        if normalized.hasPrefix("Sources/") || normalized.hasPrefix("Plugins/") { return true }
        return false
    }
}
