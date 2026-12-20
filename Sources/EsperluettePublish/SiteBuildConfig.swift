public import AemiCSS
public import AemiCSSOptimizer
public import EsperluetteAssets
public import EsperluetteCore
public import EsperluetteHTML
public import EsperluetteSVG

/// Hosting target preset controlling precompression and edge artifact emission.
public enum HostingTarget: Sendable, Hashable {
    /// Cloudflare Pages: edge handles gzip/Brotli natively (`precompress: false`), strict `_headers` & `_redirects`.
    case cloudflarePages
    /// GitHub Pages: emits `.nojekyll` and static HTML `<meta http-equiv="refresh">` redirect stubs
    /// for route aliases (works cleanly under subpath `siteBaseURL`s like `https://<owner>.github.io/<repo>`).
    case githubPages
    /// Generic static host (Nginx/Caddy/S3): precompresses `.gz`/`.br`/`.zst` sibling files.
    case genericStatic
}

/// Type-erased page entry passed into ``SiteBuilder``.
public struct SitePageEntry: Sendable {
    public let route: RouteContext
    public let pageKind: PageKind
    public let section: PageSection
    public let isLocalized: Bool
    public let aliases: [RouteAlias]
    public let relativeSegment: String?
    public let navigationTitle: String?
    public let lastModified: String?
    public let render: @Sendable (RenderScope, [CSSClass: String], String?, String?) -> (PageMetadata, RenderedPage)
    public let renderWithPreferences:
        @Sendable (RenderScope, [CSSClass: String], String?, String?) -> (PageMetadata, RenderedPage, PreferenceValues)

    public init<P: Page>(
        _ page: P,
        route: RouteContext,
        section: PageSection? = nil,
        isLocalized: Bool? = nil,
        aliases: [RouteAlias]? = nil,
        relativeSegment: String? = nil,
        navigationTitle: String? = nil,
        lastModified: String? = nil
    ) {
        let typedRoute = route.pageTypeID == nil ? route.withPageType(P.self) : route
        self.route = typedRoute
        self.pageKind = P.pageKind
        self.section = section ?? P.routeSection
        self.isLocalized = isLocalized ?? P.isLocalized
        self.aliases = aliases ?? P.routeAliases
        self.relativeSegment = relativeSegment ?? P.relativeRouteSegment
        self.navigationTitle = navigationTitle ?? P.navigationTitle(for: typedRoute.locale)
        self.lastModified = lastModified
        let renderFull:
            @Sendable (RenderScope, [CSSClass: String], String?, String?) -> (
                PageMetadata, RenderedPage, PreferenceValues
            ) = { scope, classMap, extCSS, inlineCSS in
                RenderScope.$current.withValue(scope) {
                    let (rendered, prefs) = PageRenderer.renderWithPreferences(
                        page,
                        scope: scope,
                        cssClassMap: classMap,
                        externalCSSPath: extCSS,
                        inlineCSS: inlineCSS
                    )
                    return (page.metadata, rendered, prefs)
                }
            }
        self.renderWithPreferences = renderFull
        self.render = { scope, classMap, extCSS, inlineCSS in
            let (meta, rendered, _) = renderFull(scope, classMap, extCSS, inlineCSS)
            return (meta, rendered)
        }
    }

    private init(
        route: RouteContext,
        pageKind: PageKind,
        section: PageSection,
        isLocalized: Bool,
        aliases: [RouteAlias],
        relativeSegment: String?,
        navigationTitle: String?,
        lastModified: String?,
        render: @escaping @Sendable (RenderScope, [CSSClass: String], String?, String?) -> (PageMetadata, RenderedPage),
        renderWithPreferences:
            @escaping @Sendable (RenderScope, [CSSClass: String], String?, String?) -> (
                PageMetadata, RenderedPage, PreferenceValues
            )
    ) {
        self.route = route
        self.pageKind = pageKind
        self.section = section
        self.isLocalized = isLocalized
        self.aliases = aliases
        self.relativeSegment = relativeSegment
        self.navigationTitle = navigationTitle
        self.lastModified = lastModified
        self.render = render
        self.renderWithPreferences = renderWithPreferences
    }

    /// Returns a copy of this entry with `crumb` prepended to its route's ancestor trail.
    public func withPrependedAncestor(_ crumb: NavigationCrumb) -> SitePageEntry {
        SitePageEntry(
            route: route.withPrependedAncestor(crumb),
            pageKind: pageKind,
            section: section,
            isLocalized: isLocalized,
            aliases: aliases,
            relativeSegment: relativeSegment,
            navigationTitle: navigationTitle,
            lastModified: lastModified,
            render: render,
            renderWithPreferences: renderWithPreferences
        )
    }
}

/// Optional progressive-enhancement features for a static website. All default to disabled
/// so sites ship zero executable JavaScript unless explicitly opted in.
public struct SiteFeatures: Sendable, Hashable {
    /// Emit `/assets/webmcp.<hash>.js` registering read-only `navigator.modelContext` tools
    /// (requires `agentDiscovery.enabled`). Default: `false`.
    public var webMCP = false
    /// Emit `/assets/morph.<hash>.js` enabling slot-diffing GPU WAAPI blur-morph page transitions
    /// (honors `prefers-reduced-motion` and `prefers-reduced-transparency`). Default: `false`.
    public var pageTransitions = false
    /// Optimize inline `<svg>` elements and emitted `.svg` files inside `dist/` via `EsperluetteSVG`
    /// during site builds (originals in source directories are never modified). Pure build-time
    /// optimization (zero runtime JS). Default: `false`.
    public var optimizeSVGs = false
    /// Optimization preset used when `optimizeSVGs` is enabled. Default: `.tight` (near-lossless).
    public var svgPreset: SVGOptimizePreset = .tight

    public init(
        webMCP: Bool = false,
        pageTransitions: Bool = false,
        optimizeSVGs: Bool = false,
        svgPreset: SVGOptimizePreset = .tight
    ) {
        self.webMCP = webMCP
        self.pageTransitions = pageTransitions
        self.optimizeSVGs = optimizeSVGs
        self.svgPreset = svgPreset
    }
}

/// Site-wide build configuration consumed by ``SiteBuilder``.
public struct SiteBuildConfig: Sendable {
    public let title: String
    public let summary: String
    public let siteHost: String
    public let siteBaseURL: String
    public let mode: RenderMode
    public let hosting: HostingTarget
    public let styleSheet: StyleSheet
    public let cssOptimization: CSSOptimizationOptions
    public let environment: EnvironmentValues
    public let redirects: [RedirectRule]
    /// All locales supported by the site (used by ``RouteAliasGenerator/localePrefixes``).
    public let supportedLocales: [LocaleIdentifier]
    /// Canonical locale prefix strategy configured for the site.
    public let localePrefixStrategy: LocalePrefixStrategy
    /// Canonical trailing-slash URL style for emitted links, canonicals, sitemaps, and redirect targets.
    public let urlStyle: URLStyle
    /// Composable alias generators evaluated for every emitted page (defaults to `[.inheritParentAliases, .localePrefixes]`).
    public let aliasGenerators: [RouteAliasGenerator]
    public let additionalKnownPaths: Set<String>
    public let additionalSitemapEntries: [SitemapEntry]
    public let additionalLLMsSections: [LLMsSection]
    public let contentSignals: ContentSignals
    public let agentDiscovery: AgentDiscoveryConfig
    public let features: SiteFeatures
    public let precompress: Bool
    public let emitSpeculationRules: Bool
    /// Optional persistent disk cache directory (e.g. `.esperluette/cache`) for content-addressed
    /// incremental SVG optimization and build artifact reuse.
    public let cacheDirectory: String?

    public init(
        title: String,
        summary: String,
        siteHost: String,
        siteBaseURL: String,
        mode: RenderMode = .release,
        hosting: HostingTarget = .cloudflarePages,
        styleSheet: StyleSheet = StyleSheet(),
        cssOptimization: CSSOptimizationOptions = CSSOptimizationOptions(),
        environment: EnvironmentValues = EnvironmentValues(),
        redirects: [RedirectRule] = [],
        supportedLocales: [LocaleIdentifier] = [.english],
        localePrefixStrategy: LocalePrefixStrategy = .omitDefault,
        urlStyle: URLStyle = .none,
        aliasGenerators: [RouteAliasGenerator] = [.inheritParentAliases, .localePrefixes],
        additionalKnownPaths: Set<String> = [],
        additionalSitemapEntries: [SitemapEntry] = [],
        additionalLLMsSections: [LLMsSection] = [],
        contentSignals: ContentSignals = ContentSignals(),
        agentDiscovery: AgentDiscoveryConfig = AgentDiscoveryConfig(),
        features: SiteFeatures = SiteFeatures(),
        precompress: Bool? = nil,
        emitSpeculationRules: Bool = true,
        cacheDirectory: String? = nil
    ) {
        self.title = title
        self.summary = summary
        self.siteHost = siteHost
        self.siteBaseURL = siteBaseURL
        self.mode = mode
        self.hosting = hosting
        self.styleSheet = styleSheet
        self.cssOptimization = cssOptimization
        self.environment = environment
        self.redirects = redirects
        self.supportedLocales = supportedLocales.isEmpty ? [.english] : supportedLocales
        self.localePrefixStrategy = localePrefixStrategy
        self.urlStyle = urlStyle
        self.aliasGenerators = aliasGenerators
        self.additionalKnownPaths = additionalKnownPaths
        self.additionalSitemapEntries = additionalSitemapEntries
        self.additionalLLMsSections = additionalLLMsSections
        self.contentSignals = contentSignals
        self.agentDiscovery = agentDiscovery
        self.features = features
        self.precompress = precompress ?? (hosting == .genericStatic)
        self.emitSpeculationRules = emitSpeculationRules
        self.cacheDirectory = cacheDirectory
    }

    public init(
        configuration: SiteConfiguration,
        mode: RenderMode = .release,
        environment: EnvironmentValues = EnvironmentValues(),
        redirects: [RedirectRule] = [],
        emitSpeculationRules: Bool = true,
        cacheDirectory: String? = nil
    ) {
        self.init(
            title: configuration.title,
            summary: configuration.summary,
            siteHost: configuration.host,
            siteBaseURL: configuration.baseURL,
            mode: mode,
            hosting: configuration.hosting,
            styleSheet: configuration.additionalStyleSheet.map { configuration.styleSheet + $0 }
                ?? configuration.styleSheet,
            cssOptimization: configuration.cssOptimization,
            environment: environment,
            redirects: redirects,
            supportedLocales: configuration.supportedLocales,
            localePrefixStrategy: configuration.localePrefixStrategy,
            urlStyle: configuration.urlStyle,
            aliasGenerators: configuration.aliasGenerators,
            additionalKnownPaths: configuration.additionalKnownPaths,
            additionalSitemapEntries: configuration.additionalSitemapEntries,
            additionalLLMsSections: configuration.additionalLLMsSections,
            agentDiscovery: configuration.agentDiscovery,
            features: configuration.features,
            emitSpeculationRules: emitSpeculationRules,
            cacheDirectory: cacheDirectory
        )
    }
}

/// Report returned by ``SiteBuilder/build(pages:config:outputDirectory:)``.
public struct SiteBuildReport: Sendable {
    public let emittedFiles: [String]
    public let harvestedCodepoints: CodepointHarvester
    public let auditFindings: [AuditFinding]
    public let cssStats: CSSOptimizationStats?
    public let cacheStats: BuildCacheStats

    public init(
        emittedFiles: [String],
        harvestedCodepoints: CodepointHarvester,
        auditFindings: [AuditFinding],
        cssStats: CSSOptimizationStats? = nil,
        cacheStats: BuildCacheStats = .zero
    ) {
        self.emittedFiles = emittedFiles
        self.harvestedCodepoints = harvestedCodepoints
        self.auditFindings = auditFindings
        self.cssStats = cssStats
        self.cacheStats = cacheStats
    }

    public var hasErrors: Bool {
        auditFindings.contains { $0.severity == .error }
    }
}
