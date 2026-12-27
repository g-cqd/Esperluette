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
    public var assets: [SiteAsset]

    public init(
        title: String,
        description: String,
        canonicalPath: String? = nil,
        openGraphType: String = "website",
        openGraphImage: String? = nil,
        robots: String? = nil,
        jsonLD: [String] = [],
        scripts: [SiteScript] = [],
        assets: [SiteAsset] = []
    ) {
        (
            self.title, self.description, self.canonicalPath, self.openGraphType,
            self.openGraphImage, self.robots, self.jsonLD, self.scripts, self.assets
        ) = (
            title, description, canonicalPath, openGraphType,
            openGraphImage, robots, jsonLD, scripts, assets
        )
    }
}

/// A routable static page in an Esperluette site.
public protocol Page: PageParent, Sendable {
    associatedtype Body: View
    associatedtype Parent: PageParent = NoParent
    associatedtype Anchor: PageAnchor = NoAnchor

    /// Normalized path relative to the site root (e.g. `"/"`, `"/about"`, `"/about/ats"`).
    static var routePath: String { get }

    /// Discriminates clean-URL pages from HTTP error pages emitted as `<code>.html`.
    static var pageKind: PageKind { get }

    /// Whether declarative route builders emit localized variants for every supported locale.
    static var isLocalized: Bool { get }

    /// Sitemap and build section identifier (e.g. `.pages`, `.archive`, `.error`).
    static var routeSection: PageSection { get }

    /// Redirect aliases that permanently/temporarily point to this page's canonical URL.
    static var routeAliases: [RouteAlias] { get }

    /// Relative child segment when this page was composed beneath `Parent` (e.g. `"ats"`).
    static var relativeRouteSegment: String? { get }

    /// Optional short label used in parent back-links and breadcrumbs for the given locale.
    static func navigationTitle(for locale: LocaleIdentifier) -> String?

    var metadata: PageMetadata { get }

    @ViewBuilder
    var body: Body { get }
}

extension Page {
    public static var pageKind: PageKind { .page }
    public static var isLocalized: Bool { true }
    public static var routeSection: PageSection { .pages }
    public static var routeAliases: [RouteAlias] { [] }
    public static var relativeRouteSegment: String? { nil }
    public static func navigationTitle(for _: LocaleIdentifier) -> String? { nil }
}
