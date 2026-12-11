internal import Foundation

/// Predefined site directory convention for filesystem-backed ``DataProvider``s.
public enum SiteDirectory: Sendable, Hashable, ExpressibleByStringLiteral {
    /// General content root (`"content"`).
    case content
    /// Markdown posts directory (`"_posts"`).
    case posts
    /// Structured data snapshots (`"_data"`).
    case data
    /// Static media & image assets (`"assets"`).
    case assets
    /// Verbatim public files (`"public"`).
    case `public`
    /// Any custom repository-relative directory.
    case custom(String)

    public init(stringLiteral value: String) {
        self = .custom(value)
    }

    /// Repository-relative directory path without leading or trailing slashes.
    public var relativePath: String {
        switch self {
            case .content: "content"
            case .posts: "_posts"
            case .data: "_data"
            case .assets: "assets"
            case .public: "public"
            case .custom(let raw): raw.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }
    }

    /// Joins a child filename or relative subpath beneath this directory.
    public func path(_ relative: String) -> String {
        let clean = relative.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let base = relativePath
        guard !base.isEmpty else { return clean }
        guard !clean.isEmpty else { return base }
        return "\(base)/\(clean)"
    }

    /// Resolves this directory (and optional child subpath) against `rootDirectory`.
    public func resolve(inRoot rootDirectory: String, child: String? = nil) -> String {
        let relative = child.map { path($0) } ?? relativePath
        if relative.hasPrefix("/") { return relative }
        return URL(fileURLWithPath: rootDirectory).appendingPathComponent(relative).path
    }
}
