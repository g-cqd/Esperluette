/// A compile-time typed destination within an Esperluette site (for dynamic/parameterized routes).
public protocol SiteRoute: Sendable, Hashable {
    /// Base route path relative to the site root (without locale prefix, e.g. `"/apps/cami"`).
    var routePath: String { get }
    /// Whether this route exists in every supported locale (`true`) or only the default locale (`false`).
    var isLocalized: Bool { get }
    /// Optional URL fragment without leading `#`.
    var fragment: String? { get }
}

extension SiteRoute {
    public var isLocalized: Bool { true }
    public var fragment: String? { nil }
}
