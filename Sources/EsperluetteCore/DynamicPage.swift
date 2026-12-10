/// A parameterized page whose canonical URL, locale, and aliases are determined per instance
/// (e.g. blog articles, project detail pages).
public protocol DynamicPage: Page {
    associatedtype Route: SiteRoute

    /// Strongly-typed destination identifying this page instance.
    var route: Route { get }

    /// Explicit locale when this instance renders for a single language (e.g. an archived post).
    /// Return `nil` to expand across all supported site locales when `route.isLocalized` is `true`.
    var pageLocale: LocaleIdentifier? { get }

    /// Optional ISO-8601 `lastmod` timestamp for sitemaps.
    var lastModified: String? { get }

    /// Additional redirect aliases specific to this page instance.
    var instanceAliases: [RouteAlias] { get }
}

extension DynamicPage {
    public static var routePath: String { "/" }
    public var pageLocale: LocaleIdentifier? { nil }
    public var lastModified: String? { nil }
    public var instanceAliases: [RouteAlias] { [] }
}
