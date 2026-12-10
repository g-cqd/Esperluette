/// A resolved ancestor in a page's navigation trail (outermost parent to immediate parent).
public struct NavigationCrumb: Sendable, Hashable {
    /// Emitted URL path for this ancestor in the active locale (e.g. `"/fr/about"` or `"/archive"`).
    public let path: String
    /// Canonical base path without locale prefix (e.g. `"/about"` or `"/archive"`).
    public let basePath: String
    /// Optional human-readable label for breadcrumbs or parent back-links.
    public let title: String?
    /// Whether this ancestor page is localized across site locales.
    public let isLocalized: Bool
    /// Direct aliases declared on this ancestor (available to ``RouteAliasGenerator``).
    public let aliases: [RouteAlias]
    /// Runtime identity of the ancestor's ``Page`` type for compile-time typed subtree checks.
    public let pageTypeID: ObjectIdentifier?

    public init(
        path: String,
        basePath: String,
        title: String? = nil,
        isLocalized: Bool = true,
        aliases: [RouteAlias] = [],
        pageTypeID: ObjectIdentifier? = nil
    ) {
        self.path = path.isEmpty ? "/" : path
        self.basePath = RoutePath.normalize(basePath)
        self.title = title
        self.isLocalized = isLocalized
        self.aliases = aliases
        self.pageTypeID = pageTypeID
    }
}
