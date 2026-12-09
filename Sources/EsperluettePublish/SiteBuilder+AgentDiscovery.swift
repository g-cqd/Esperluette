internal import Foundation

extension SiteBuilder {
    // swiftlint:disable:next function_parameter_count
    static func writeAgentDiscoveryArtifacts(
        config: SiteBuildConfig,
        headersConfig: CloudflareHeadersConfig,
        webMCP: WebMCPAsset.Emitted?,
        stickyHeader: WebMCPAsset.Emitted,
        pages: [LLMsPageSummary],
        root: String,
        emitted: inout [String]
    ) throws {
        let stickyName = URL(fileURLWithPath: stickyHeader.relativePath).lastPathComponent
        pruneStaleHashedAsset(in: root, prefix: "sticky.", extension: "js", keeping: stickyName)
        try writeAsset(
            Array(stickyHeader.source.utf8),
            relative: stickyHeader.relativePath,
            root: root,
            compress: config.precompress,
            emitted: &emitted
        )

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
                redirects: config.redirects
            )
            try writeRaw(Array(worker.utf8), relative: "_worker.js", root: root, emitted: &emitted)
        }
    }
}
