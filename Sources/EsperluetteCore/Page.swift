/// Metadata describing an emitted HTML document's `<head>` properties.
public struct PageMetadata: Sendable, Hashable {
    public var title: String
    public var description: String
    public var canonicalPath: String?
    public var openGraphType: String
    public var openGraphImage: String?
    public var robots: String?
    public var jsonLD: [String]
    public var scripts: [SiteScript]

    public init(
        title: String,
        description: String,
        canonicalPath: String? = nil,
        openGraphType: String = "website",
        openGraphImage: String? = nil,
        robots: String? = nil,
        jsonLD: [String] = [],
        scripts: [SiteScript] = []
    ) {
        (
            self.title, self.description, self.canonicalPath, self.openGraphType,
            self.openGraphImage, self.robots, self.jsonLD, self.scripts
        ) = (
            title, description, canonicalPath, openGraphType,
            openGraphImage, robots, jsonLD, scripts
        )
    }
}

/// A routable static page in an Esperluette site.
public protocol Page: Sendable {
    associatedtype Body: View

    /// Normalized path relative to the site root (e.g. `"/"`, `"/about"`, `"/archive"`).
    static var routePath: String { get }

    /// Whether declarative route builders emit localized variants for every supported locale.
    static var isLocalized: Bool { get }

    /// Sitemap section name (e.g. `"pages"`, `"archive"`).
    static var routeSection: String { get }

    var metadata: PageMetadata { get }

    @ViewBuilder
    var body: Body { get }
}

extension Page {
    public static var isLocalized: Bool { true }
    public static var routeSection: String { "pages" }
}
