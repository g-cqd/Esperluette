/// Metadata describing an emitted HTML document's `<head>` properties.
public struct PageMetadata: Sendable, Hashable {
    public let title: String
    public let description: String
    public let canonicalPath: String?
    public let openGraphType: String
    public let openGraphImage: String?
    public let robots: String?
    public let jsonLD: [String]

    public init(
        title: String,
        description: String,
        canonicalPath: String? = nil,
        openGraphType: String = "website",
        openGraphImage: String? = nil,
        robots: String? = nil,
        jsonLD: [String] = []
    ) {
        self.title = title
        self.description = description
        self.canonicalPath = canonicalPath
        self.openGraphType = openGraphType
        self.openGraphImage = openGraphImage
        self.robots = robots
        self.jsonLD = jsonLD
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
