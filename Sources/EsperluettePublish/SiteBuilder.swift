internal import AemiCSS
internal import AemiCSSLinter
internal import AemiCSSOptimizer
internal import AemiHTML
internal import Dispatch
internal import EsperluetteAssets
internal import EsperluetteCore
internal import EsperluetteHTML
internal import EsperluetteSVG
internal import Foundation
internal import Synchronization

/// Builds a complete static site atomically (`AemiIO.AtomicFile`): HTML pages, Markdown twins,
/// content-hashed CSS, precompressed `.gz`/`.zst`/`.br`, Cloudflare `_headers`/`_redirects`,
/// sectioned sitemaps, `robots.txt`, `llms.txt`, harvested font codepoints, and conformance audit.
public enum SiteBuilder {
    public static func build(
        pages: [SitePageEntry],
        config: SiteBuildConfig,
        outputDirectory: String
    ) throws -> SiteBuildReport {
        let webMCPEnabled =
            config.agentDiscovery.enabled && (config.features.webMCP || config.agentDiscovery.emitWebMCP)
        let webMCP = webMCPEnabled ? try WebMCPAsset.render() : nil
        let morph = config.features.pageTransitions ? try WebMCPAsset.renderMorph() : nil
        var state = BuildAccumulator(
            speculation: config.emitSpeculationRules ? SEOArtifacts.speculationRules() : nil,
            webMCP: webMCP,
            morph: morph
        )
        var findings: [AuditFinding] = []
        let cssStats = try buildPages(
            sheet: config.styleSheet,
            pages: pages,
            config: config,
            outputDirectory: outputDirectory,
            state: &state,
            findings: &findings
        )

        state.sitemapEntries.append(contentsOf: config.additionalSitemapEntries)
        try writeMetadataArtifacts(config: config, state: state, root: outputDirectory, emitted: &state.emitted)
        findings.append(contentsOf: SiteAuditor.auditAgentDiscovery(config.agentDiscovery))

        var knownPaths = Set(pages.map(\.route.path))
        knownPaths.formUnion(config.additionalKnownPaths)
        for extra in config.additionalSitemapEntries { knownPaths.insert(extra.path) }
        for emittedPath in state.emitted {
            knownPaths.insert(emittedPath.hasPrefix("/") ? emittedPath : "/\(emittedPath)")
        }

        let renderedPages = state.renderedHTMLByPath
        let perPageFindings = Mutex<[[AuditFinding]]>(Array(repeating: [], count: renderedPages.count))
        let siteHost = config.siteHost
        let knownSnapshot = knownPaths
        DispatchQueue.concurrentPerform(iterations: renderedPages.count) { idx in
            let (path, html) = renderedPages[idx]
            let doc = HTMLParser.parse(Array(html.utf8))
            var local = WHATWGValidator.validate(document: doc, route: path)
            local.append(
                contentsOf: SiteAuditor.auditHTML(html, path: path, siteHost: siteHost, knownPaths: knownSnapshot)
            )
            perPageFindings.withLock { $0[idx] = local }
        }
        for batch in perPageFindings.withLock({ $0 }) {
            findings.append(contentsOf: batch)
        }
        return SiteBuildReport(
            emittedFiles: state.emitted.sorted(),
            harvestedCodepoints: state.harvester,
            auditFindings: findings,
            cssStats: cssStats
        )
    }

    private static func probePages(
        _ pages: [SitePageEntry],
        environment: EnvironmentValues
    ) -> (docs: [(route: String, document: HTMLDocument)], componentSheets: [StyleSheet]) {
        let probeResults = Mutex<[(route: String, doc: HTMLDocument, styles: [StyleSheet])?]>(
            Array(repeating: nil, count: pages.count)
        )
        DispatchQueue.concurrentPerform(iterations: pages.count) { idx in
            let entry = pages[idx]
            let probeScope = RenderScope(environment: environment, route: entry.route, mode: .debug)
            let (_, rendered) = entry.render(probeScope, [:], nil, nil)
            let doc = HTMLParser.parse(Array(rendered.html.utf8))
            probeResults.withLock { $0[idx] = (entry.route.path, doc, rendered.aemiComponentStyles) }
        }
        var parsedDocs: [(route: String, document: HTMLDocument)] = []
        parsedDocs.reserveCapacity(pages.count)
        var componentSheets: [StyleSheet] = []
        var seen: Set<StyleSheet> = []
        for item in probeResults.withLock({ $0 }).compactMap(\.self) {
            for compSheet in item.styles where seen.insert(compSheet).inserted {
                componentSheets.append(compSheet)
            }
            parsedDocs.append((route: item.route, document: item.doc))
        }
        return (parsedDocs, componentSheets)
    }

    // swiftlint:disable:next function_parameter_count
    private static func buildPages(
        sheet: StyleSheet,
        pages: [SitePageEntry],
        config: SiteBuildConfig,
        outputDirectory: String,
        state: inout BuildAccumulator,
        findings: inout [AuditFinding]
    ) throws -> CSSOptimizationStats {
        let (parsedDocs, componentSheets) = probePages(pages, environment: config.environment)

        let effectiveSheet = componentSheets.reduce(sheet) { $0 + $1 }
        for diag in AemiCSSLinter.lint(effectiveSheet) {
            findings.append(
                AuditFinding(
                    severity: diag.severity == .error ? .error : .warning,
                    path: diag.location.map { "\($0.fileID):\($0.line)" } ?? "stylesheet",
                    rule: diag.ruleID,
                    message: diag.message
                )
            )
        }

        var opts = config.cssOptimization
        if config.mode == .debug { opts.compactClasses = false }
        let optimized = AemiCSSOptimizer.optimize(effectiveSheet, documents: parsedDocs, options: opts)

        var sharedCSSHref: String?
        let sharedName = optimized.sharedHash.map { "s.\($0).css" }
        pruneStaleSharedCSS(in: outputDirectory, keeping: sharedName)
        if let sharedCSS = optimized.sharedCSS, let sharedName {
            let relCSS = "assets/\(sharedName)"
            sharedCSSHref = "/\(relCSS)"
            state.earlyHintCSS.insert("/\(relCSS)")
            state.harvester.harvest(sharedCSS)
            validateEmittedCSS(sharedCSS, path: "/\(relCSS)", into: &findings)
            try writeAsset(
                Array(sharedCSS.utf8),
                relative: relCSS,
                root: outputDirectory,
                compress: config.precompress,
                emitted: &state.emitted
            )
        }

        let svgCache = config.features.optimizeSVGs ? SVGOptimizationCache() : nil
        let svgOptions = SVGOptimizeOptions.preset(config.features.svgPreset)
        let finalRenders = Mutex<[(PageMetadata, RenderedPage, String)?]>(Array(repeating: nil, count: pages.count))
        let classMap = optimized.classMap
        let perPageInline = optimized.perPageInlineCSS
        let sharedHref = sharedCSSHref
        DispatchQueue.concurrentPerform(iterations: pages.count) { idx in
            let entry = pages[idx]
            let scope = RenderScope(environment: config.environment, route: entry.route, mode: config.mode)
            let inlineCSS = perPageInline[entry.route.path]
            let (meta, rendered) = entry.render(scope, classMap, sharedHref, inlineCSS)
            let optimizedHTML =
                svgCache.map { SVGOptimizer.optimizeInlineSVGs(in: rendered.html, options: svgOptions, cache: $0) }
                ?? rendered.html
            finalRenders.withLock { $0[idx] = (meta, rendered, optimizedHTML) }
        }

        for (idx, item) in finalRenders.withLock({ $0 }).enumerated() {
            guard let (meta, rendered, optimizedHTML) = item else { continue }
            let entry = pages[idx]
            if let inlineCSS = perPageInline[entry.route.path] {
                validateEmittedCSS(inlineCSS, path: entry.route.path, into: &findings)
            }
            try finalizeEmittedPage(
                entry: entry,
                meta: meta,
                rendered: rendered,
                baseHTML: optimizedHTML,
                config: config,
                root: outputDirectory,
                state: &state
            )
        }
        return optimized.stats
    }

    private struct BuildAccumulator {
        let speculation: (scriptTag: String, cspHash: String)?
        let webMCP: WebMCPAsset.Emitted?
        let morph: WebMCPAsset.Emitted?
        var emitted: [String] = []
        var harvester = CodepointHarvester(includeBaseline: true)
        var styleHashes: [String] = []
        var scriptHashes: [String]
        var earlyHintCSS: Set<String> = []
        var sitemapEntries: [SitemapEntry] = []
        var llmsSummaries: [LLMsPageSummary] = []
        var renderedHTMLByPath: [(String, String)] = []

        init(
            speculation: (scriptTag: String, cspHash: String)?,
            webMCP: WebMCPAsset.Emitted?,
            morph: WebMCPAsset.Emitted?
        ) {
            self.speculation = speculation
            self.webMCP = webMCP
            self.morph = morph
            self.scriptHashes = speculation.map { [$0.cspHash] } ?? []
        }
    }

    // swiftlint:disable:next function_parameter_count
    private static func finalizeEmittedPage(
        entry: SitePageEntry,
        meta: PageMetadata,
        rendered: RenderedPage,
        baseHTML: String,
        config: SiteBuildConfig,
        root: String,
        state: inout BuildAccumulator
    ) throws {
        let htmlRel = filePath(forRoute: entry.route.path, ext: "html")
        let isErrorPage = entry.section == "error" || entry.route.path.hasSuffix(".html")
        var tailScripts = ""
        if !isErrorPage {
            if let morph = state.morph { tailScripts += morph.scriptTag }
            if let webMCP = state.webMCP { tailScripts += webMCP.scriptTag }
        }
        if let spec = state.speculation { tailScripts += spec.scriptTag }
        if baseHTML.contains("data-lqip") {
            let lqip = SEOArtifacts.lqipRevealScript()
            tailScripts = lqip.scriptTag + tailScripts
            state.scriptHashes.append(lqip.cspHash)
        }
        let finalHTML = tailScripts.isEmpty ? baseHTML : injectBeforeBodyClose(tailScripts, into: baseHTML)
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
        if let hash = rendered.styleCSPHash { state.styleHashes.append(hash) }
        state.renderedHTMLByPath.append((entry.route.path, finalHTML))
    }

    private static func writeMetadataArtifacts(
        config: SiteBuildConfig,
        state: BuildAccumulator,
        root: String,
        emitted: inout [String]
    ) throws {
        let headersConfig = CloudflareHeadersConfig(
            styleHashes: state.styleHashes,
            scriptHashes: state.scriptHashes,
            allowSelfScripts: state.webMCP != nil || state.morph != nil,
            earlyHintStylesheets: state.earlyHintCSS.sorted(),
            allowAPICatalogLink: config.agentDiscovery.enabled
        )
        let headers = CloudflareArtifacts.renderHeaders(headersConfig)
        try writeRaw(Array(headers.utf8), relative: "_headers", root: root, emitted: &emitted)

        if !config.redirects.isEmpty {
            let redirects = CloudflareArtifacts.renderRedirects(config.redirects)
            try writeRaw(Array(redirects.utf8), relative: "_redirects", root: root, emitted: &emitted)
        }
        let sitemaps = SEOArtifacts.renderSitemaps(entries: state.sitemapEntries, siteBaseURL: config.siteBaseURL)
        try writeTextFiles(sitemaps, root: root, emitted: &emitted)
        let aiCatalogURL = config.agentDiscovery.enabled ? "\(config.siteBaseURL)/.well-known/ai-catalog.json" : nil
        let robots = SEOArtifacts.renderRobotsTxt(
            siteBaseURL: config.siteBaseURL,
            signals: config.contentSignals,
            aiCatalogURL: aiCatalogURL
        )
        try writeRaw(Array(robots.utf8), relative: "robots.txt", root: root, emitted: &emitted)

        let llms = SEOArtifacts.renderLLMsTxt(
            siteTitle: config.title,
            siteSummary: config.summary,
            siteBaseURL: config.siteBaseURL,
            pages: state.llmsSummaries,
            extraSections: config.additionalLLMsSections
        )
        try writeRaw(Array(llms.index.utf8), relative: "llms.txt", root: root, emitted: &emitted)
        try writeRaw(Array(llms.full.utf8), relative: "llms-full.txt", root: root, emitted: &emitted)

        try writeAgentDiscoveryArtifacts(
            config: config,
            headersConfig: headersConfig,
            webMCP: state.webMCP,
            morph: state.morph,
            pages: state.llmsSummaries,
            root: root,
            emitted: &emitted
        )
    }
}
