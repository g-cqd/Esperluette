public import AemiCSS
public import AemiCSSOptimizer
public import EsperluetteAssets
public import EsperluetteCore

/// Declarative identity for a static website built with Esperluette.
public struct SiteIdentity: Sendable {
    public let title: String
    public let summary: String
    public let host: String
    public let baseURL: String

    public init(title: String, summary: String, host: String, baseURL: String) {
        self.title = title
        self.summary = summary
        self.host = host
        self.baseURL = baseURL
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
    public var styleSheet: AemiCSS.StyleSheet
    public var cssOptimization = CSSOptimizationOptions()
    public var hosting: HostingTarget = .cloudflarePages
    public var paths = Paths()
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
        styleSheet: AemiCSS.StyleSheet,
        configure: (inout Self) -> Void = { _ in }
    ) {
        self.identity = identity
        self.styleSheet = styleSheet
        configure(&self)
    }
}

/// Build-time filesystem context passed to a ``Site``'s route and artifact builders.
public struct SiteBuildContext: Sendable {
    public let rootDirectory: String
    public let outputDirectory: String
    public let configuration: SiteConfiguration

    public init(rootDirectory: String, outputDirectory: String, configuration: SiteConfiguration) {
        self.rootDirectory = rootDirectory
        self.outputDirectory = outputDirectory
        self.configuration = configuration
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

    public func localizedEntries<P: Page>(
        basePath: String,
        section: String = "pages",
        lastModified: String? = nil,
        make: (LocaleIdentifier) -> P
    ) -> [SitePageEntry] {
        var alts: [LocaleIdentifier: String] = [:]
        for loc in configuration.supportedLocales {
            alts[loc] = Self.localizedPath(basePath, locale: loc, defaultLocale: configuration.defaultLocale)
        }
        return configuration.supportedLocales.map { loc in
            let path = alts[loc] ?? basePath
            let ctx = route(path, locale: loc, alternates: alts)
            return SitePageEntry(make(loc), route: ctx, section: section, lastModified: lastModified)
        }
    }

    private static func localizedPath(
        _ basePath: String,
        locale: LocaleIdentifier,
        defaultLocale: LocaleIdentifier
    ) -> String {
        if locale == defaultLocale { return basePath }
        let prefix = "/\(locale.languageCode)"
        return basePath == "/" ? "\(prefix)/" : "\(prefix)\(basePath)"
    }
}

/// Post-build static site artifact (static copies, OpenGraph PNGs, PDFs, or custom exports).
public enum SiteArtifact: Sendable {
    case mergeDirectory(source: String, destination: String)
    case copyItem(source: String, destination: String)
    case openGraph([OpenGraphCardSpec])
    case cachedPDFs(cacheDirectory: String, jobs: @Sendable (String) -> [PDFExportJob])
    case custom(@Sendable (SiteBuildContext) throws -> Void)
}

public typealias SiteRouteBuilder = ArrayResultBuilder<SitePageEntry>
public typealias SiteArtifactBuilder = ArrayResultBuilder<SiteArtifact>

/// Declarative root protocol for an Esperluette static website (`@main struct MySite: Site`).
public protocol Site: Sendable {
    init()
    var configuration: SiteConfiguration { get }
    @SiteRouteBuilder func routes(in context: SiteBuildContext) throws -> [SitePageEntry]
    @SiteArtifactBuilder func artifacts(in context: SiteBuildContext) throws -> [SiteArtifact]
}

extension Site {
    @SiteArtifactBuilder
    public func artifacts(in context: SiteBuildContext) throws -> [SiteArtifact] { [] }

    public static func main() {
        SiteCLIRunner.run(site: Self())
    }
}
