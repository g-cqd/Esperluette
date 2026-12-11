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
        let mountPrefix = RoutePath.mountPrefix(fromBaseURL: config.siteBaseURL)
        let webMCPEnabled =
            config.agentDiscovery.enabled && (config.features.webMCP || config.agentDiscovery.emitWebMCP)
        let webMCP = webMCPEnabled ? try WebMCPAsset.render() : nil
        let morph = config.features.pageTransitions ? try WebMCPAsset.renderMorph() : nil
        var state = BuildAccumulator(
            speculation: config.emitSpeculationRules ? SEOArtifacts.speculationRules(mountPrefix: mountPrefix) : nil,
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

        let resolvedRedirects = resolveRedirects(pages: pages, config: config, findings: &findings)
        state.sitemapEntries.append(contentsOf: config.additionalSitemapEntries)
        try writeMetadataArtifacts(
            config: config,
            redirects: resolvedRedirects,
            state: state,
            root: outputDirectory,
            emitted: &state.emitted
        )
        findings.append(contentsOf: SiteAuditor.auditAgentDiscovery(config.agentDiscovery))

        var knownPaths = Set(pages.map(\.route.path))
        for rule in resolvedRedirects { knownPaths.insert(rule.from) }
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
            cssStats: cssStats,
            cacheStats: state.cacheStats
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
            try writeMountedText(
                sharedCSS,
                relative: relCSS,
                config: config,
                root: outputDirectory,
                emitted: &state.emitted
            )
        }

        let persistentCache = config.cacheDirectory.map { PersistentBuildCache(directory: $0) }
        let svgCache: SVGOptimizationCache? =
            config.features.optimizeSVGs
            ? (persistentCache?.makeSVGCache(preset: config.features.svgPreset) ?? SVGOptimizationCache())
            : nil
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
        if let svgCache {
            let svgStats = svgCache.stats()
            state.cacheStats = BuildCacheStats(hits: svgStats.hits, misses: svgStats.misses)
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

    struct BuildAccumulator {
        let speculation: (scriptTag: String, cspHash: String)?
        let webMCP: WebMCPAsset.Emitted?
        let morph: WebMCPAsset.Emitted?
        var emitted: [String] = []
        var harvester = CodepointHarvester(includeBaseline: true)
        var styleHashes: [String] = []
        var scriptHashes: [String]
        var routeScriptCSPs: [RouteScriptCSP] = []
        var emittedScriptPaths: Set<String> = []
        var earlyHintCSS: Set<String> = []
        var sitemapEntries: [SitemapEntry] = []
        var llmsSummaries: [LLMsPageSummary] = []
        var renderedHTMLByPath: [(String, String)] = []
        var cacheStats: BuildCacheStats = .zero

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
        let isErrorPage = entry.pageKind.isError
        let htmlRel = emittedHTMLPath(for: entry)
        var tailScripts = ""
        if !isErrorPage {
            if let morph = state.morph { tailScripts += morph.scriptTag }
            if let webMCP = state.webMCP { tailScripts += webMCP.scriptTag }
        }
        if let spec = state.speculation { tailScripts += spec.scriptTag }
        if !meta.scripts.isEmpty {
            let resolved = SiteScriptEmitter.resolve(meta.scripts)
            tailScripts += resolved.scriptTagsHTML
            for asset in resolved.assets where state.emittedScriptPaths.insert(asset.relativePath).inserted {
                try writeAsset(
                    asset.bytes,
                    relative: asset.relativePath,
                    root: root,
                    compress: config.precompress,
                    emitted: &state.emitted
                )
            }
            if resolved.requiresRouteCSPOverride {
                let cspPath = isErrorPage ? "/\(htmlRel)" : entry.route.path
                state.routeScriptCSPs.append(
                    RouteScriptCSP(
                        path: cspPath,
                        allowSelfScripts: resolved.allowSelfScripts,
                        scriptHashes: resolved.inlineScriptHashes
                    )
                )
            }
        }
        if baseHTML.contains("data-lqip") {
            let lqip = SEOArtifacts.lqipRevealScript()
            tailScripts = lqip.scriptTag + tailScripts
            state.scriptHashes.append(lqip.cspHash)
        }
        let finalHTML = tailScripts.isEmpty ? baseHTML : injectBeforeBodyClose(tailScripts, into: baseHTML)
        try writeMountedText(finalHTML, relative: htmlRel, config: config, root: root, emitted: &state.emitted)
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
                    section: entry.section.rawValue,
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

    private static func writeMountedText(
        _ content: String,
        relative: String,
        config: SiteBuildConfig,
        root: String,
        emitted: inout [String]
    ) throws {
        let mountPrefix = RoutePath.mountPrefix(fromBaseURL: config.siteBaseURL)
        let mounted = applyMountPrefix(content, prefix: mountPrefix)
        try writeAsset(
            Array(mounted.utf8),
            relative: relative,
            root: root,
            compress: config.precompress,
            emitted: &emitted
        )
    }
}
