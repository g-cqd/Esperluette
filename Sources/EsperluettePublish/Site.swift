public import AemiCSS
public import AemiCSSOptimizer
public import EsperluetteAssets
public import EsperluetteCore
public import Foundation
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
    public var styleSheet: StyleSheet
    public var cssOptimization = CSSOptimizationOptions()
    public var hosting: HostingTarget = .cloudflarePages
    public var paths = Paths()
    /// Automatically stage conventional static files (`assets/`, `public/`, `favicon.*`,
    /// `apple-touch-icon.png`, `site.webmanifest`) when present in the repository root.
    public var autoStageStaticFiles = true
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
    public let includeDrafts: Bool

    public init(
        rootDirectory: String,
        outputDirectory: String,
        configuration: SiteConfiguration,
        cache: BuildDataCache = BuildDataCache(),
        includeDrafts: Bool = false
    ) {
        self.rootDirectory = rootDirectory
        self.outputDirectory = outputDirectory
        self.configuration = configuration
        self.cache = cache
        self.includeDrafts = includeDrafts
    }

    /// Resolves a repository-relative path against ``rootDirectory``.
    public func path(_ relative: String) -> String {
        URL(fileURLWithPath: rootDirectory).appendingPathComponent(relative).path
    }

    /// Decodes a JSON file once per build session and memoizes the result by `(Type, relativePath)`.
    public func loadJSON<T: Decodable & Sendable>(
        _ type: T.Type,
        from relativePath: String,
        decoder: JSONDecoder = JSONDecoder()
    ) throws -> T {
        let fullPath = path(relativePath)
        return try cache.load(type, key: fullPath) {
            let data = try Data(contentsOf: URL(fileURLWithPath: fullPath))
            return try decoder.decode(type, from: data)
        }
    }

    public func route(
        _ path: String,
        locale: LocaleIdentifier? = nil,
        alternates: [LocaleIdentifier: String] = [:]
    ) -> RouteContext {
        RouteContext(
            siteHost: configuration.host,
            siteBaseURL: configuration.baseURL,
            path: path,
            locale: locale ?? configuration.defaultLocale,
            defaultLocale: configuration.defaultLocale,
            alternateLocales: alternates
        )
    }

    /// Builds one or more ``SitePageEntry`` values from a ``Page`` using its `@Page` route metadata
    /// (`routePath`, `isLocalized`, `routeSection`), with optional overrides.
    public func page<P: Page>(
        _ page: P,
        path: String? = nil,
        section: String? = nil,
        localized: Bool? = nil,
        lastModified: String? = nil
    ) -> [SitePageEntry] {
        let basePath = path ?? P.routePath
        let resolvedSection = section ?? P.routeSection
        let shouldLocalize = localized ?? P.isLocalized
        if shouldLocalize {
            return localizedEntries(basePath: basePath, section: resolvedSection, lastModified: lastModified) { _ in
                page
            }
        }
        return [
            SitePageEntry(
                page,
                route: route(basePath, locale: configuration.defaultLocale),
                section: resolvedSection,
                lastModified: lastModified
            )
        ]
    }

    public func localizedEntries<P: Page>(
        basePath: String,
        section: String = "pages",
        lastModified: String? = nil,
        make: (LocaleIdentifier) -> P
    ) -> [SitePageEntry] {
        var alts: [LocaleIdentifier: String] = [:]
        for loc in configuration.supportedLocales {
            alts[loc] = RouteContext.localizedPath(basePath, locale: loc, defaultLocale: configuration.defaultLocale)
        }
        return configuration.supportedLocales.map { loc in
            let path = alts[loc] ?? basePath
            let ctx = route(path, locale: loc, alternates: alts)
            return SitePageEntry(make(loc), route: ctx, section: section, lastModified: lastModified)
        }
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
}

/// Declarative route builder accepting ``SitePageEntry``, `[SitePageEntry]`, or any ``Page`` directly
/// (auto-expanding localized variants from `@Page` metadata via ``SiteBuildContext/current``).
@resultBuilder
public enum SiteRouteBuilder: ArrayCombiningResultBuilder {
    public typealias ResultElement = SitePageEntry

    public static func buildExpression(_ entry: SitePageEntry) -> [SitePageEntry] { [entry] }
    public static func buildExpression(_ entries: [SitePageEntry]) -> [SitePageEntry] { entries }

    public static func buildExpression<P: Page>(_ page: P) -> [SitePageEntry] {
        guard let ctx = SiteBuildContext.current else {
            let fallback = RouteContext(siteHost: "localhost", siteBaseURL: "https://localhost", path: P.routePath)
            return [SitePageEntry(page, route: fallback, section: P.routeSection)]
        }
        return ctx.page(page)
    }
}

public typealias SiteArtifactBuilder = ArrayResultBuilder<SiteArtifact>

/// Declarative root protocol for an Esperluette static website (`@main struct MySite: Site`).
public protocol Site: Sendable {
    init()
    var configuration: SiteConfiguration { get }
    func configureEnvironment(_ environment: inout EnvironmentValues, in context: SiteBuildContext) throws
    @SiteRouteBuilder func routes(in context: SiteBuildContext) throws -> [SitePageEntry]
    @SiteArtifactBuilder func artifacts(in context: SiteBuildContext) throws -> [SiteArtifact]
}

extension Site {
    public func configureEnvironment(_ environment: inout EnvironmentValues, in context: SiteBuildContext) throws {}

    @SiteArtifactBuilder
    public func artifacts(in context: SiteBuildContext) throws -> [SiteArtifact] { [] }

    public static func main() {
        SiteCLIRunner.run(site: Self())
    }
}
