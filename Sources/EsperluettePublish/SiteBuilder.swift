internal import AemiCSS
internal import AemiCSSLinter
internal import AemiCSSOptimizer
internal import AemiHTML
internal import AemiIO
internal import EsperluetteAssets
internal import EsperluetteCSS
internal import EsperluetteCore
internal import EsperluetteHTML
internal import Foundation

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
        var findings: [AuditFinding] = []
        var cssStats: CSSOptimizationStats?

        if let sheet = config.styleSheet {
            cssStats = try buildWithAemiCSS(
                sheet: sheet,
                pages: pages,
                config: config,
                outputDirectory: outputDirectory,
                state: &state,
                findings: &findings
            )
        } else {
            for entry in pages {
                let scope = RenderScope(environment: config.environment, route: entry.route, mode: config.mode)
                let (meta, rendered) = entry.render(scope, config.baseStyles, config.cssDelivery)
                try finalizeEmittedPage(
                    entry: entry,
                    meta: meta,
                    rendered: rendered,
                    config: config,
                    root: outputDirectory,
                    emitExternalCSS: true,
                    state: &state
                )
            }
        }

        state.sitemapEntries.append(contentsOf: config.additionalSitemapEntries)
        try writeMetadataArtifacts(config: config, state: state, root: outputDirectory, emitted: &state.emitted)

        var knownPaths = Set(pages.map(\.route.path))
        knownPaths.formUnion(config.additionalKnownPaths)
        for extra in config.additionalSitemapEntries { knownPaths.insert(extra.path) }

        for (path, html) in state.renderedHTMLByPath {
            let doc = HTMLParser.parse(Array(html.utf8))
            findings.append(contentsOf: WHATWGValidator.validate(document: doc, route: path))
            findings.append(
                contentsOf: SiteAuditor.auditHTML(html, path: path, siteHost: config.siteHost, knownPaths: knownPaths)
            )
        }
        return SiteBuildReport(
            emittedFiles: state.emitted.sorted(),
            harvestedCodepoints: state.harvester,
            auditFindings: findings,
            cssStats: cssStats
        )
    }

    // swiftlint:disable:next function_parameter_count
    private static func buildWithAemiCSS(
        sheet: AemiCSS.StyleSheet,
        pages: [SitePageEntry],
        config: SiteBuildConfig,
        outputDirectory: String,
        state: inout BuildAccumulator,
        findings: inout [AuditFinding]
    ) throws -> CSSOptimizationStats {
        for diag in AemiCSSLinter.lint(sheet) {
            findings.append(
                AuditFinding(
                    severity: diag.severity == .error ? .error : .warning,
                    path: diag.location.map { "\($0.fileID):\($0.line)" } ?? "stylesheet",
                    rule: diag.ruleID,
                    message: diag.message
                )
            )
        }

        var parsedDocs: [(route: String, document: HTMLDocument)] = []
        for entry in pages {
            let probeScope = RenderScope(environment: config.environment, route: entry.route, mode: .debug)
            let (_, rendered) = entry.renderWithAemiCSS(probeScope, [:], nil, nil)
            parsedDocs.append((route: entry.route.path, document: HTMLParser.parse(Array(rendered.html.utf8))))
        }

        var opts = config.cssOptimization
        if config.mode == .debug { opts.compactClasses = false }
        let optimized = AemiCSSOptimizer.optimize(sheet, documents: parsedDocs, options: opts)

        var sharedCSSHref: String?
        if let sharedCSS = optimized.sharedCSS, let hash = optimized.sharedHash {
            let relCSS = "assets/s.\(hash).css"
            sharedCSSHref = "/\(relCSS)"
            state.earlyHintCSS.insert("/\(relCSS)")
            state.harvester.harvest(sharedCSS)
            try writeAsset(
                Array(sharedCSS.utf8),
                relative: relCSS,
                root: outputDirectory,
                compress: config.precompress,
                emitted: &state.emitted
            )
        }

        for entry in pages {
            let scope = RenderScope(environment: config.environment, route: entry.route, mode: config.mode)
            let inlineCSS = optimized.perPageInlineCSS[entry.route.path]
            let (meta, rendered) = entry.renderWithAemiCSS(scope, optimized.classMap, sharedCSSHref, inlineCSS)
            try finalizeEmittedPage(
                entry: entry,
                meta: meta,
                rendered: rendered,
                config: config,
                root: outputDirectory,
                emitExternalCSS: false,
                state: &state
            )
        }
        return optimized.stats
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

    // swiftlint:disable:next function_parameter_count
    private static func finalizeEmittedPage(
        entry: SitePageEntry,
        meta: PageMetadata,
        rendered: RenderedPage,
        config: SiteBuildConfig,
        root: String,
        emitExternalCSS: Bool,
        state: inout BuildAccumulator
    ) throws {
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
        if emitExternalCSS, let extCSS = rendered.externalCSSPath {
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
