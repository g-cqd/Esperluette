public import AemiCSS
public import AemiCSSOptimizer
public import EsperluetteAssets
public import EsperluetteCSS
public import EsperluetteCore
public import EsperluetteHTML
public import EsperluetteSVG

/// Hosting target preset controlling precompression and edge artifact emission.
public enum HostingTarget: Sendable, Hashable {
    /// Cloudflare Pages: edge handles gzip/Brotli natively (`precompress: false`), strict `_headers` & `_redirects`.
    case cloudflarePages
    /// Generic static host (Nginx/Caddy/S3): precompresses `.gz`/`.br`/`.zst` sibling files.
    case genericStatic
}

/// Type-erased page entry passed into ``SiteBuilder``.
public struct SitePageEntry: Sendable {
    public let route: RouteContext
    public let section: String
    public let lastModified: String?
    public let render: @Sendable (RenderScope, [CSSRule], CSSDelivery) -> (PageMetadata, RenderedPage)
    public let renderWithAemiCSS:
        @Sendable (RenderScope, [CSSClass: String], String?, String?) -> (PageMetadata, RenderedPage)

    public init<P: Page>(
        _ page: P,
        route: RouteContext,
        section: String = "pages",
        lastModified: String? = nil
    ) {
        self.route = route
        self.section = section
        self.lastModified = lastModified
        self.render = { scope, baseStyles, delivery in
            (page.metadata, PageRenderer.render(page, scope: scope, baseStyles: baseStyles, cssDelivery: delivery))
        }
        self.renderWithAemiCSS = { scope, classMap, extCSS, inlineCSS in
            (
                page.metadata,
                PageRenderer.renderWithAemiCSS(
                    page,
                    scope: scope,
                    cssClassMap: classMap,
                    externalCSSPath: extCSS,
                    inlineCSS: inlineCSS
                )
            )
        }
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
    public let cssDelivery: CSSDelivery
    public let baseStyles: [CSSRule]
    public let styleSheet: AemiCSS.StyleSheet?
    public let cssOptimization: CSSOptimizationOptions
    public let environment: EnvironmentValues
    public let redirects: [RedirectRule]
    public let additionalKnownPaths: Set<String>
    public let additionalSitemapEntries: [SitemapEntry]
    public let additionalLLMsSections: [LLMsSection]
    public let contentSignals: ContentSignals
    public let agentDiscovery: AgentDiscoveryConfig
    public let features: SiteFeatures
    public let precompress: Bool
    public let emitSpeculationRules: Bool

    public init(
        title: String,
        summary: String,
        siteHost: String,
        siteBaseURL: String,
        mode: RenderMode = .release,
        hosting: HostingTarget = .cloudflarePages,
        cssDelivery: CSSDelivery = .automatic(),
        baseStyles: [CSSRule] = [],
        styleSheet: AemiCSS.StyleSheet? = nil,
        cssOptimization: CSSOptimizationOptions = CSSOptimizationOptions(),
        environment: EnvironmentValues = EnvironmentValues(),
        redirects: [RedirectRule] = [],
        additionalKnownPaths: Set<String> = [],
        additionalSitemapEntries: [SitemapEntry] = [],
        additionalLLMsSections: [LLMsSection] = [],
        contentSignals: ContentSignals = ContentSignals(),
        agentDiscovery: AgentDiscoveryConfig = AgentDiscoveryConfig(),
        features: SiteFeatures = SiteFeatures(),
        precompress: Bool? = nil,
        emitSpeculationRules: Bool = true
    ) {
        self.title = title
        self.summary = summary
        self.siteHost = siteHost
        self.siteBaseURL = siteBaseURL
        self.mode = mode
        self.hosting = hosting
        self.cssDelivery = cssDelivery
        self.baseStyles = baseStyles
        self.styleSheet = styleSheet
        self.cssOptimization = cssOptimization
        self.environment = environment
        self.redirects = redirects
        self.additionalKnownPaths = additionalKnownPaths
        self.additionalSitemapEntries = additionalSitemapEntries
        self.additionalLLMsSections = additionalLLMsSections
        self.contentSignals = contentSignals
        self.agentDiscovery = agentDiscovery
        self.features = features
        self.precompress = precompress ?? (hosting == .genericStatic)
        self.emitSpeculationRules = emitSpeculationRules
    }
}

/// Report returned by ``SiteBuilder/build(pages:config:outputDirectory:)``.
public struct SiteBuildReport: Sendable {
    public let emittedFiles: [String]
    public let harvestedCodepoints: CodepointHarvester
    public let auditFindings: [AuditFinding]
    public let cssStats: CSSOptimizationStats?

    public init(
        emittedFiles: [String],
        harvestedCodepoints: CodepointHarvester,
        auditFindings: [AuditFinding],
        cssStats: CSSOptimizationStats? = nil
    ) {
        self.emittedFiles = emittedFiles
        self.harvestedCodepoints = harvestedCodepoints
        self.auditFindings = auditFindings
        self.cssStats = cssStats
    }

    public var hasErrors: Bool {
        auditFindings.contains { $0.severity == .error }
    }
}
