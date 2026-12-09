internal import AemiIO
public import EsperluetteAssets
public import EsperluetteCSS
public import EsperluetteCore
public import EsperluetteHTML
internal import Foundation

/// Type-erased page entry passed into ``SiteBuilder``.
public struct SitePageEntry: Sendable {
    public let route: RouteContext
    public let section: String
    public let lastModified: String?
    public let render: @Sendable (RenderScope, [CSSRule], CSSDelivery) -> (PageMetadata, RenderedPage)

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
    }
}

/// Site-wide build configuration consumed by ``SiteBuilder``.
public struct SiteBuildConfig: Sendable {
    public let title: String
    public let summary: String
    public let siteHost: String
    public let siteBaseURL: String
    public let mode: RenderMode
    public let cssDelivery: CSSDelivery
    public let baseStyles: [CSSRule]
    public let environment: EnvironmentValues
    public let redirects: [RedirectRule]
    public let additionalKnownPaths: Set<String>
    public let additionalSitemapEntries: [SitemapEntry]
    public let contentSignals: ContentSignals
    public let precompress: Bool
    public let emitSpeculationRules: Bool

    public init(
        title: String,
        summary: String,
        siteHost: String,
        siteBaseURL: String,
        mode: RenderMode = .release,
        cssDelivery: CSSDelivery = .automatic(),
        baseStyles: [CSSRule] = [],
        environment: EnvironmentValues = EnvironmentValues(),
        redirects: [RedirectRule] = [],
        additionalKnownPaths: Set<String> = [],
        additionalSitemapEntries: [SitemapEntry] = [],
        contentSignals: ContentSignals = ContentSignals(),
        precompress: Bool = true,
        emitSpeculationRules: Bool = true
    ) {
        self.title = title
        self.summary = summary
        self.siteHost = siteHost
        self.siteBaseURL = siteBaseURL
        self.mode = mode
        self.cssDelivery = cssDelivery
        self.baseStyles = baseStyles
        self.environment = environment
        self.redirects = redirects
        self.additionalKnownPaths = additionalKnownPaths
        self.additionalSitemapEntries = additionalSitemapEntries
        self.contentSignals = contentSignals
        self.precompress = precompress
        self.emitSpeculationRules = emitSpeculationRules
    }
}

/// Report returned by ``SiteBuilder/build(pages:config:outputDirectory:)``.
public struct SiteBuildReport: Sendable {
    public let emittedFiles: [String]
    public let harvestedCodepoints: CodepointHarvester
    public let auditFindings: [AuditFinding]

    public var hasErrors: Bool {
        auditFindings.contains { $0.severity == .error }
    }
}

/// Builds a complete static site atomically (`AemiIO.AtomicFile`): HTML pages, Markdown twins,
/// content-hashed CSS, precompressed `.gz`/`.zst`/`.br`, Cloudflare `_headers`/`_redirects`,
/// sectioned sitemaps, `robots.txt`, `llms.txt`, harvested font codepoints, and conformance audit.
public enum SiteBuilder {
    public static func build(
        pages: [SitePageEntry],
        config: SiteBuildConfig,
        outputDirectory: String
    ) throws -> SiteBuildReport {
        var state = BuildAccumulator(speculation: config.emitSpeculationRules ? SEOArtifacts.speculationRules() : nil)
        for entry in pages {
            try emitPage(entry, config: config, root: outputDirectory, state: &state)
        }
        state.sitemapEntries.append(contentsOf: config.additionalSitemapEntries)
        try writeMetadataArtifacts(config: config, state: state, root: outputDirectory, emitted: &state.emitted)

        var knownPaths = Set(pages.map(\.route.path))
        knownPaths.formUnion(config.additionalKnownPaths)
        for extra in config.additionalSitemapEntries { knownPaths.insert(extra.path) }
        var findings: [AuditFinding] = []
        for (path, html) in state.renderedHTMLByPath {
            findings.append(
                contentsOf: SiteAuditor.auditHTML(html, path: path, siteHost: config.siteHost, knownPaths: knownPaths)
            )
        }
        return SiteBuildReport(
            emittedFiles: state.emitted.sorted(),
            harvestedCodepoints: state.harvester,
            auditFindings: findings
        )
    }

    private struct BuildAccumulator {
        let speculation: (scriptTag: String, cspHash: String)?
        var emitted: [String] = []
        var harvester = CodepointHarvester(includeBaseline: true)
        var styleHashes: [String] = []
        var scriptHashes: [String]
        var earlyHintCSS: Set<String> = []
        var sitemapEntries: [SitemapEntry] = []
        var llmsSummaries: [LLMsPageSummary] = []
        var renderedHTMLByPath: [(String, String)] = []

        init(speculation: (scriptTag: String, cspHash: String)?) {
            self.speculation = speculation
            self.scriptHashes = speculation.map { [$0.cspHash] } ?? []
        }
    }

    private static func emitPage(
        _ entry: SitePageEntry,
        config: SiteBuildConfig,
        root: String,
        state: inout BuildAccumulator
    ) throws {
        let scope = RenderScope(environment: config.environment, route: entry.route, mode: config.mode)
        let (meta, rendered) = entry.render(scope, config.baseStyles, config.cssDelivery)
        let finalHTML =
            state.speculation.map { injectBeforeBodyClose($0.scriptTag, into: rendered.html) } ?? rendered.html

        let htmlRel = filePath(forRoute: entry.route.path, ext: "html")
        let isErrorPage = entry.section == "error" || entry.route.path.hasSuffix(".html")
        try writeAsset(
            Array(finalHTML.utf8),
            relative: htmlRel,
            root: root,
            compress: config.precompress,
            emitted: &state.emitted
        )
        if !isErrorPage {
            let mdRel = markdownPath(forRoute: entry.route.path)
            try writeAsset(
                Array(rendered.markdown.utf8),
                relative: mdRel,
                root: root,
                compress: config.precompress,
                emitted: &state.emitted
            )
            state.sitemapEntries.append(
                SitemapEntry(
                    section: entry.section,
                    path: entry.route.path,
                    lastModified: entry.lastModified,
                    alternates: entry.route.alternateLocales,
                    defaultAlternatePath: entry.route.alternateLocales[entry.route.defaultLocale]
                )
            )
            state.llmsSummaries.append(
                LLMsPageSummary(
                    title: meta.title,
                    description: meta.description,
                    path: entry.route.path,
                    markdownPath: "/\(mdRel)",
                    markdownBody: rendered.markdown
                )
            )
        }

        state.harvester.harvest(finalHTML)
        state.harvester.harvest(rendered.linkedCSS.css)

        if let hash = rendered.styleCSPHash { state.styleHashes.append(hash) }
        if let extCSS = rendered.externalCSSPath {
            state.earlyHintCSS.insert(extCSS)
            let relCSS = extCSS.hasPrefix("/") ? String(extCSS.dropFirst()) : extCSS
            try writeAsset(
                Array(rendered.linkedCSS.css.utf8),
                relative: relCSS,
                root: root,
                compress: config.precompress,
                emitted: &state.emitted
            )
        }
        state.renderedHTMLByPath.append((entry.route.path, finalHTML))
    }

    private static func writeMetadataArtifacts(
        config: SiteBuildConfig,
        state: BuildAccumulator,
        root: String,
        emitted: inout [String]
    ) throws {
        let headers = CloudflareArtifacts.renderHeaders(
            CloudflareHeadersConfig(
                styleHashes: state.styleHashes,
                scriptHashes: state.scriptHashes,
                earlyHintStylesheets: state.earlyHintCSS.sorted()
            )
        )
        try writeRaw(Array(headers.utf8), relative: "_headers", root: root, emitted: &emitted)

        if !config.redirects.isEmpty {
            let redirects = CloudflareArtifacts.renderRedirects(config.redirects)
            try writeRaw(Array(redirects.utf8), relative: "_redirects", root: root, emitted: &emitted)
        }
        let sitemaps = SEOArtifacts.renderSitemaps(entries: state.sitemapEntries, siteBaseURL: config.siteBaseURL)
        for (name, xml) in sitemaps.sorted(by: { $0.key < $1.key }) {
            try writeRaw(Array(xml.utf8), relative: name, root: root, emitted: &emitted)
        }
        let robots = SEOArtifacts.renderRobotsTxt(siteBaseURL: config.siteBaseURL, signals: config.contentSignals)
        try writeRaw(Array(robots.utf8), relative: "robots.txt", root: root, emitted: &emitted)

        let llms = SEOArtifacts.renderLLMsTxt(
            siteTitle: config.title,
            siteSummary: config.summary,
            siteBaseURL: config.siteBaseURL,
            pages: state.llmsSummaries
        )
        try writeRaw(Array(llms.index.utf8), relative: "llms.txt", root: root, emitted: &emitted)
        try writeRaw(Array(llms.full.utf8), relative: "llms-full.txt", root: root, emitted: &emitted)
    }

    private static func writeAsset(
        _ bytes: [UInt8],
        relative: String,
        root: String,
        compress: Bool,
        emitted: inout [String]
    ) throws {
        try writeRaw(bytes, relative: relative, root: root, emitted: &emitted)
        guard compress else { return }
        let variants = Precompressor.compress(bytes)
        if let gz = variants.gzip { try writeRaw(gz, relative: "\(relative).gz", root: root, emitted: &emitted) }
        if let zst = variants.zstd { try writeRaw(zst, relative: "\(relative).zst", root: root, emitted: &emitted) }
        if let br = variants.brotli { try writeRaw(br, relative: "\(relative).br", root: root, emitted: &emitted) }
    }

    private static func writeRaw(_ bytes: [UInt8], relative: String, root: String, emitted: inout [String]) throws {
        let fullURL = URL(fileURLWithPath: root).appendingPathComponent(relative)
        try FileManager.default.createDirectory(
            at: fullURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try AtomicFile.replace(at: fullURL.path, with: bytes)
        emitted.append(relative)
    }

    private static func filePath(forRoute route: String, ext: String) -> String {
        let trimmed = route.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if trimmed.isEmpty { return "index.\(ext)" }
        if trimmed.hasSuffix(".\(ext)") { return trimmed }
        return "\(trimmed)/index.\(ext)"
    }

    private static func markdownPath(forRoute route: String) -> String {
        let trimmed = route.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return trimmed.isEmpty ? "index.md" : "\(trimmed).md"
    }

    private static func injectBeforeBodyClose(_ snippet: String, into html: String) -> String {
        guard let range = html.range(of: "</body>", options: .backwards) else { return html + snippet }
        var copy = html
        copy.insert(contentsOf: snippet, at: range.lowerBound)
        return copy
    }
}
