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
