/// A redirect alias pointing an alternate URL to a page's canonical URL.
public struct RouteAlias: Sendable, Hashable, ExpressibleByStringLiteral {
    /// Source path relative to site root (e.g. `"/cv"`).
    public let path: String
    /// HTTP redirect status code (default `301`).
    public let status: Int
    /// Whether localized pages should also emit locale-prefixed aliases (e.g. `"/fr/cv"` -> `"/fr/about"`).
    public let localized: Bool

    public init(_ path: String, status: Int = 301, localized: Bool = true) {
        self.path = RoutePath.normalize(path)
        self.status = status
        self.localized = localized
    }

    public init(stringLiteral value: String) {
        self.init(value)
    }
}
