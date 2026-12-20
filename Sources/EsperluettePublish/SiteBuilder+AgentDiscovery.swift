internal import EsperluetteCore
internal import Foundation

extension SiteBuilder {
    static func writeMetadataArtifacts(
        config: SiteBuildConfig,
        redirects: [RedirectRule],
        state: BuildAccumulator,
        root: String,
        emitted: inout [String]
    ) throws {
        let headersConfig = CloudflareHeadersConfig(
            styleHashes: state.styleHashes,
            scriptHashes: state.scriptHashes,
            allowSelfScripts: state.webMCP != nil || state.morph != nil,
            routeScriptCSPs: state.routeScriptCSPs,
            earlyHintStylesheets: state.earlyHintCSS.sorted(),
            allowAPICatalogLink: config.agentDiscovery.enabled
        )
        if config.hosting == .githubPages {
            try writeRaw([], relative: ".nojekyll", root: root, emitted: &emitted)
            try writeGitHubPagesRedirects(
                redirects,
                siteBaseURL: config.siteBaseURL,
                urlStyle: config.urlStyle,
                root: root,
                emitted: &emitted
            )
        } else {
            let headers = CloudflareArtifacts.renderHeaders(headersConfig)
            try writeRaw(Array(headers.utf8), relative: "_headers", root: root, emitted: &emitted)

            if !redirects.isEmpty {
                let renderedRedirects = CloudflareArtifacts.renderRedirects(redirects)
                try writeRaw(Array(renderedRedirects.utf8), relative: "_redirects", root: root, emitted: &emitted)
            }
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
            redirects: redirects,
            headersConfig: headersConfig,
            webMCP: state.webMCP,
            morph: state.morph,
            pages: state.llmsSummaries,
            root: root,
            emitted: &emitted
        )
    }

    // swiftlint:disable:next function_parameter_count
    static func writeAgentDiscoveryArtifacts(
        config: SiteBuildConfig,
        redirects: [RedirectRule],
        headersConfig: CloudflareHeadersConfig,
        webMCP: WebMCPAsset.Emitted?,
        morph: WebMCPAsset.Emitted?,
        pages: [LLMsPageSummary],
        root: String,
        emitted: inout [String]
    ) throws {
        pruneStaleHashedAsset(in: root, prefix: "sticky.", extension: "js", keeping: nil)

        let currentMorphName = morph.map { URL(fileURLWithPath: $0.relativePath).lastPathComponent }
        pruneStaleHashedAsset(in: root, prefix: "morph.", extension: "js", keeping: currentMorphName)
        if let morph {
            try writeAsset(
                Array(morph.source.utf8),
                relative: morph.relativePath,
                root: root,
                compress: config.precompress,
                emitted: &emitted
            )
        }

        let currentWebMCPName = webMCP.map { URL(fileURLWithPath: $0.relativePath).lastPathComponent }
        pruneStaleHashedAsset(in: root, prefix: "webmcp.", extension: "js", keeping: currentWebMCPName)
        guard config.agentDiscovery.enabled else { return }

        if let webMCP {
            try writeAsset(
                Array(webMCP.source.utf8),
                relative: webMCP.relativePath,
                root: root,
                compress: config.precompress,
                emitted: &emitted
            )
        }

        let input = AgentArtifacts.Input(
            siteTitle: config.title,
            siteSummary: config.summary,
            siteHost: config.siteHost,
            siteBaseURL: config.siteBaseURL,
            pages: pages,
            config: config.agentDiscovery
        )
        try writeTextFiles(try AgentArtifacts.render(input), root: root, emitted: &emitted)

        if config.hosting == .cloudflarePages && config.agentDiscovery.emitCloudflareWorker {
            let routes = try CloudflareWorkerArtifact.renderRoutesJSON()
            try writeRaw(Array(routes.utf8), relative: "_routes.json", root: root, emitted: &emitted)
            let worker = try CloudflareWorkerArtifact.renderWorkerJS(
                siteHost: config.siteHost,
                agentConfig: config.agentDiscovery,
                headersConfig: headersConfig,
                redirects: redirects
            )
            try writeRaw(Array(worker.utf8), relative: "_worker.js", root: root, emitted: &emitted)
        }
    }

    private static func writeGitHubPagesRedirects(
        _ redirects: [RedirectRule],
        siteBaseURL: String,
        urlStyle: URLStyle,
        root: String,
        emitted: inout [String]
    ) throws {
        let mountPrefix = RoutePath.mountPrefix(fromBaseURL: siteBaseURL)
        for rule in redirects where rule.status >= 300 && rule.status < 400 && !rule.from.contains("*") {
            let rel = filePath(forRoute: rule.from, ext: "html")
            let targetHref: String
            let canonicalURL: String
            if rule.to.hasPrefix("https://") || rule.to.hasPrefix("http://") {
                targetHref = rule.to
                canonicalURL = rule.to
            } else {
                let formattedTo =
                    urlStyle == .trailingSlash
                    ? RoutePath.format(rule.to, style: .trailingSlash)
                    : (rule.to.hasPrefix("/") ? rule.to : "/\(rule.to)")
                targetHref = RoutePath.mount(formattedTo, prefix: mountPrefix)
                canonicalURL = "\(siteBaseURL)\(formattedTo)"
            }
            let escapedHref = SEOArtifacts.escapeXML(targetHref)
            let escapedCanonical = SEOArtifacts.escapeXML(canonicalURL)
            let stub =
                "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\">"
                + "<meta http-equiv=\"refresh\" content=\"0;url=\(escapedHref)\">"
                + "<link rel=\"canonical\" href=\"\(escapedCanonical)\">"
                + "<title>Redirecting</title></head>"
                + "<body><p><a href=\"\(escapedHref)\">Redirecting…</a></p></body></html>"
            try writeRaw(Array(stub.utf8), relative: rel, root: root, emitted: &emitted)
        }
    }
}
