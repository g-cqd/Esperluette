public import AemiCSS
public import AemiCSSOptimizer
public import AemiJSON
public import EsperluetteAssets
public import EsperluetteCore
internal import Foundation
internal import Synchronization

/// Declarative identity for a static website built with Esperluette.
public struct SiteIdentity: Sendable, Hashable {
    public let title: String
    public let summary: String
    public let host: String
    public let baseURL: String

    public init(title: String, summary: String, host: String, baseURL: String? = nil) {
        self.title = title
        self.summary = summary
        self.host = host
        self.baseURL = baseURL ?? "https://\(host)"
    }
}

/// Declarative configuration for a static website built with Esperluette.
public struct SiteConfiguration: Sendable {
    public struct Paths: Sendable {
        public var catalog: String
        public var symbols: String
        public var redirects: String

        public init(
            catalog: String = "Sources/Site/Resources/Localizable.xcstrings",
            symbols: String = ".esperluette/symbols",
            redirects: String = "_redirects"
        ) {
            self.catalog = catalog
            self.symbols = symbols
            self.redirects = redirects
        }
    }

    public var identity: SiteIdentity
    public var defaultLocale: LocaleIdentifier = .english
    public var supportedLocales: [LocaleIdentifier] = [.english]
    /// Controls whether the default locale omits its prefix (`"/about"`) or prefixes every locale (`"/en/about"`).
    public var localePrefixStrategy: LocalePrefixStrategy = .omitDefault
    public var styleSheet: StyleSheet
    public var cssOptimization = CSSOptimizationOptions()
    public var hosting: HostingTarget = .cloudflarePages
    public var paths = Paths()
    /// Automatically stage conventional static files (`assets/`, `public/`, `favicon.*`,
    /// `apple-touch-icon.png`, `site.webmanifest`) when present in the repository root.
    public var autoStageStaticFiles = true
    /// Composable alias generators producing redirects for emitted pages
    /// (defaults to `[.inheritParentAliases, .localePrefixes]`).
    public var aliasGenerators: [RouteAliasGenerator] = [.inheritParentAliases, .localePrefixes]
    public var additionalKnownPaths: Set<String> = []
    public var additionalSitemapEntries: [SitemapEntry] = []
    public var additionalLLMsSections: [LLMsSection] = []
    public var agentDiscovery = AgentDiscoveryConfig()
    public var features = SiteFeatures()

    public var title: String { identity.title }
    public var summary: String { identity.summary }
    public var host: String { identity.host }
    public var baseURL: String { identity.baseURL }

    public init(
        identity: SiteIdentity,
        styleSheet: StyleSheet = StyleSheet(),
        configure: (inout Self) -> Void = { _ in }
    ) {
        self.identity = identity
        self.styleSheet = styleSheet
        configure(&self)
    }

    /// Concise convention-over-configuration initializer (`baseURL` defaults to `https://<host>`,
    /// `defaultLocale` defaults to the first entry in `locales`).
    public init(
        title: String,
        summary: String,
        host: String,
        baseURL: String? = nil,
        locales: [LocaleIdentifier] = [.english],
        styleSheet: StyleSheet = StyleSheet(),
        configure: (inout Self) -> Void = { _ in }
    ) {
        let resolvedLocales = locales.isEmpty ? [.english] : locales
        self.identity = SiteIdentity(title: title, summary: summary, host: host, baseURL: baseURL)
        self.defaultLocale = resolvedLocales[0]
        self.supportedLocales = resolvedLocales
        self.styleSheet = styleSheet
        configure(&self)
    }
}

/// Thread-safe build-session cache for decoded JSON/content files so snapshots are parsed once per build.
public final class BuildDataCache: Sendable {
    private struct CacheKey: Hashable, Sendable {
        let typeID: ObjectIdentifier
        let path: String
    }

    private let storage = Mutex<[CacheKey: any Sendable]>([:])

    public init() {}

    public func load<T: Sendable>(_ type: T.Type, key: String, compute: () throws -> T) throws -> T {
        let cacheKey = CacheKey(typeID: ObjectIdentifier(type), path: key)
        return try storage.withLock { map in
            if let cached = map[cacheKey] as? T { return cached }
            let value = try compute()
            map[cacheKey] = value
            return value
        }
    }
}

/// Build-time filesystem context passed to a ``Site``'s environment, route, and artifact builders.
public struct SiteBuildContext: Sendable {
    @TaskLocal public static var current: SiteBuildContext?

    public let rootDirectory: String
    public let outputDirectory: String
    public let configuration: SiteConfiguration
    public let cache: BuildDataCache
    public let stores: SiteStoreRegistry
    public let includeDrafts: Bool

    public init(
        rootDirectory: String,
        outputDirectory: String,
        configuration: SiteConfiguration,
        cache: BuildDataCache = BuildDataCache(),
        stores: SiteStoreRegistry = SiteStoreRegistry(),
        includeDrafts: Bool = false
    ) {
        self.rootDirectory = rootDirectory
        self.outputDirectory = outputDirectory
        self.configuration = configuration
        self.cache = cache
        self.stores = stores
        self.includeDrafts = includeDrafts
    }

    /// Reads a preloaded ``SiteStore`` value from ``stores`` (falling back to `S.defaultValue`).
    public func store<S: SiteStore>(_ type: S.Type) -> S.Value {
        stores.value(for: type)
    }

    /// Resolves a repository-relative path against ``rootDirectory``.
    public func path(_ relative: String) -> String {
        URL(fileURLWithPath: rootDirectory).appendingPathComponent(relative).path
    }

    /// Decodes a JSON file via `AemiJSON` once per build session and memoizes by `(Type, relativePath)`.
    public func loadJSON<T: Decodable & Sendable>(
        _ type: T.Type,
        from relativePath: String,
        decoder: AemiJSON.JSONDecoder = AemiJSON.JSONDecoder()
    ) throws -> T {
        let fullPath = path(relativePath)
        return try cache.load(type, key: fullPath) {
            let data = try Data(contentsOf: URL(fileURLWithPath: fullPath))
            return try decoder.decode(type, from: data)
        }
    }

    public func route(
        _ path: String,
        basePath: String? = nil,
        locale: LocaleIdentifier? = nil,
        alternates: [LocaleIdentifier: String] = [:],
        ancestors: [NavigationCrumb] = [],
        pageTypeID: ObjectIdentifier? = nil
    ) -> RouteContext {
        RouteContext(
            siteHost: configuration.host,
            siteBaseURL: configuration.baseURL,
            path: path,
            basePath: basePath,
            locale: locale ?? configuration.defaultLocale,
            defaultLocale: configuration.defaultLocale,
            localePrefixStrategy: configuration.localePrefixStrategy,
            alternateLocales: alternates,
            ancestors: ancestors,
            pageTypeID: pageTypeID
        )
    }

    /// Builds one or more ``SitePageEntry`` values from a static ``Page`` using its `@Page` route metadata.
    public func page<P: Page>(
        _ page: P,
        path: String? = nil,
        section: PageSection? = nil,
        localized: Bool? = nil,
        lastModified: String? = nil
    ) -> [SitePageEntry] {
        let basePath = RoutePath.normalize(path ?? P.routePath)
        let resolvedSection = section ?? P.routeSection
        let shouldLocalize = localized ?? P.isLocalized
        if shouldLocalize {
            return localizedEntries(
                basePath: basePath,
                section: resolvedSection,
                lastModified: lastModified
            ) { _ in page }
        }
        return [
            SitePageEntry(
                page,
                route: route(
                    basePath,
                    basePath: basePath,
                    locale: configuration.defaultLocale,
                    pageTypeID: ObjectIdentifier(P.self)
                ),
                section: resolvedSection,
                isLocalized: false,
                lastModified: lastModified
            )
        ]
    }

    /// Builds one or more ``SitePageEntry`` values from a parameterized ``DynamicPage``.
    public func dynamicPage<P: DynamicPage>(_ page: P) -> [SitePageEntry] {
        let basePath = RoutePath.normalize(page.route.routePath)
        let allAliases = P.routeAliases + page.instanceAliases
        if let fixedLocale = page.pageLocale {
            return [
                SitePageEntry(
                    page,
                    route: route(
                        basePath,
                        basePath: basePath,
                        locale: fixedLocale,
                        pageTypeID: ObjectIdentifier(P.self)
                    ),
                    section: P.routeSection,
                    isLocalized: false,
                    aliases: allAliases,
                    lastModified: page.lastModified
                )
            ]
        }
        guard page.route.isLocalized else {
            return [
                SitePageEntry(
                    page,
                    route: route(
                        basePath,
                        basePath: basePath,
                        locale: configuration.defaultLocale,
                        pageTypeID: ObjectIdentifier(P.self)
                    ),
                    section: P.routeSection,
                    isLocalized: false,
                    aliases: allAliases,
                    lastModified: page.lastModified
                )
            ]
        }
        return localizedEntries(
            basePath: basePath,
            section: P.routeSection,
            aliases: allAliases,
            lastModified: page.lastModified
        ) { _ in page }
    }

    public func localizedEntries<P: Page>(
        basePath: String,
        section: PageSection = .pages,
        aliases: [RouteAlias]? = nil,
        lastModified: String? = nil,
        make: (LocaleIdentifier) -> P
    ) -> [SitePageEntry] {
        let cleanBase = RoutePath.normalize(basePath)
        var alts: [LocaleIdentifier: String] = [:]
        for loc in configuration.supportedLocales {
            alts[loc] = RouteContext.localizedPath(
                cleanBase,
                locale: loc,
                defaultLocale: configuration.defaultLocale,
                strategy: configuration.localePrefixStrategy
            )
        }
        return configuration.supportedLocales.map { loc in
            let path = alts[loc] ?? cleanBase
            let ctx = route(
                path,
                basePath: cleanBase,
                locale: loc,
                alternates: alts,
                pageTypeID: ObjectIdentifier(P.self)
            )
            return SitePageEntry(
                make(loc),
                route: ctx,
                section: section,
                isLocalized: true,
                aliases: aliases,
                lastModified: lastModified
            )
        }
    }

    private static func fallbackRoute<P: Page>(
        path: String,
        locale: LocaleIdentifier = .english,
        for _: P.Type
    ) -> RouteContext {
        RouteContext(
            siteHost: "localhost",
            siteBaseURL: "https://localhost",
            path: path,
            basePath: path,
            locale: locale,
            pageTypeID: ObjectIdentifier(P.self)
        )
    }

    static func resolveAny<P: Page>(_ page: P) -> [SitePageEntry] {
        if let dynamic = page as? any DynamicPage {
            return resolveCurrentDynamic(dynamic)
        }
        return resolveCurrent(page)
    }

    static func resolveCurrent<P: Page>(_ page: P) -> [SitePageEntry] {
        if let ctx = SiteBuildContext.current { return ctx.page(page) }
        return [SitePageEntry(page, route: fallbackRoute(path: P.routePath, for: P.self))]
    }

    static func resolveCurrentDynamic<P: DynamicPage>(_ page: P) -> [SitePageEntry] {
        if let ctx = SiteBuildContext.current { return ctx.dynamicPage(page) }
        let route = fallbackRoute(
            path: page.route.routePath,
            locale: page.pageLocale ?? .english,
            for: P.self
        )
        return [
            SitePageEntry(
                page,
                route: route,
                isLocalized: page.pageLocale == nil && page.route.isLocalized,
                aliases: P.routeAliases + page.instanceAliases,
                lastModified: page.lastModified
            )
        ]
    }
}

/// Post-build static site artifact (static copies, OpenGraph PNGs, RSS/Atom feeds, PDFs, or custom exports).
public enum SiteArtifact: Sendable {
    case mergeDirectory(source: String, destination: String)
    case copyItem(source: String, destination: String)
    case openGraph([OpenGraphCardSpec])
    case rssFeed(path: String = "feed.xml", items: [FeedItem])
    case atomFeed(path: String = "atom.xml", items: [FeedItem])
    case cachedPDFs(cacheDirectory: String, jobs: @Sendable (String) -> [PDFExportJob])
    case custom(@Sendable (SiteBuildContext) throws -> Void)
    case customOutput(paths: [String], @Sendable (SiteBuildContext) throws -> Void)
}

/// Declarative root route builder enforcing that only top-level pages (`Parent == NoParent`) or
/// top-level ``RouteNode`` subtrees are mounted at the site root.
@resultBuilder
public enum SiteRouteBuilder: TypedRouteBuilder {
    public typealias ResultElement = SitePageEntry
    public typealias RequiredParent = NoParent

    public static func buildExpression(_ entry: SitePageEntry) -> [SitePageEntry] { [entry] }
    public static func buildExpression(_ entries: [SitePageEntry]) -> [SitePageEntry] { entries }
}

public typealias SiteArtifactBuilder = ArrayResultBuilder<SiteArtifact>

/// Declarative root protocol for an Esperluette static website (`@main struct MySite: Site`).
public protocol Site: Sendable {
    init()
    var configuration: SiteConfiguration { get }
    @SiteStoreBuilder var stores: [SiteStoreRegistration] { get }
    func configureBuild(_ configuration: inout SiteConfiguration, in context: SiteBuildContext) throws
    func configureEnvironment(_ environment: inout EnvironmentValues, in context: SiteBuildContext) throws
    @SiteRouteBuilder func routes(in context: SiteBuildContext) throws -> [SitePageEntry]
    @SiteArtifactBuilder func artifacts(in context: SiteBuildContext) throws -> [SiteArtifact]
}

extension Site {
    @SiteStoreBuilder
    public var stores: [SiteStoreRegistration] { [] }

    public func configureBuild(_ configuration: inout SiteConfiguration, in context: SiteBuildContext) throws {}

    public func configureEnvironment(_ environment: inout EnvironmentValues, in context: SiteBuildContext) throws {}

    @SiteArtifactBuilder
    public func artifacts(in context: SiteBuildContext) throws -> [SiteArtifact] { [] }

    public static func main() {
        SiteCLIRunner.run(site: Self())
    }
}
