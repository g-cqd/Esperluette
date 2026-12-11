internal import AemiJSON
internal import Foundation

/// Generates Cloudflare Pages Advanced Mode `_routes.json` and `_worker.js` providing:
/// - `Accept: text/markdown` content negotiation with `Content-Type: text/markdown; charset=utf-8`,
///   `x-markdown-tokens`, and `Vary: Accept`
/// - Read-only Streamable HTTP MCP JSON-RPC 2.0 endpoint at `/mcp`
/// - Redirects and strict security/`Link` headers matching `_headers`
public enum CloudflareWorkerArtifact {
    public static func renderRoutesJSON() throws -> String {
        let routes = WorkerRoutes(
            version: 1,
            include: ["/*"],
            exclude: [
                "/assets/*",
                "/.well-known/*",
                "/api/*",
                "/favicon.ico",
                "/favicon.svg",
                "/apple-touch-icon.png",
                "/robots.txt",
                "/llms.txt",
                "/llms-full.txt",
                "/sitemap.xml",
                "/sitemap-*.xml"
            ]
        )
        var encoder = AemiJSON.JSONEncoder()
        encoder.options.prettyPrinted = true
        encoder.options.keyOrder = .sorted
        return String(decoding: try encoder.encodeToBytes(routes), as: UTF8.self) + "\n"
    }

    public static func renderWorkerJS(
        siteHost: String,
        agentConfig: AgentDiscoveryConfig,
        headersConfig: CloudflareHeadersConfig,
        redirects: [RedirectRule]
    ) throws -> String {
        let serverName = agentConfig.resolvedServerName(host: siteHost)
        let baseHeadersJSON = try encodeCompactJSON(
            CloudflareArtifacts.baseHeaderPairs(headersConfig).map { [$0.0, $0.1] }
        )
        let linkHeadersJSON = try encodeCompactJSON(CloudflareArtifacts.linkHeaderValues(headersConfig))
        let routeCSPsJSON = try encodeCompactJSON(CloudflareArtifacts.routeCSPValues(headersConfig))
        var redirectMap: [String: WorkerRedirect] = [:]
        for rule in redirects {
            redirectMap[rule.from] = WorkerRedirect(to: rule.to, status: rule.status)
        }
        let redirectsJSON = try encodeCompactJSON(redirectMap)
        let serverInfoJSON = try encodeCompactJSON(
            WorkerServerInfo(name: serverName, version: agentConfig.serverVersion)
        )
        let body = try WebMCPAsset.loadBundledScript(named: "cloudflare-worker")
        return [
            "const BASE_HEADERS = \(baseHeadersJSON);",
            "const LINK_HEADERS = \(linkHeadersJSON);",
            "const ROUTE_CSPS = \(routeCSPsJSON);",
            "const REDIRECTS = \(redirectsJSON);",
            "const SERVER_INFO = \(serverInfoJSON);",
            body
        ]
        .joined(separator: "\n")
    }

    private static func encodeCompactJSON<T: Encodable>(_ value: T) throws -> String {
        var encoder = AemiJSON.JSONEncoder()
        encoder.options.keyOrder = .sorted
        return String(decoding: try encoder.encodeToBytes(value), as: UTF8.self)
    }
}

private struct WorkerRoutes: Encodable {
    let version: Int
    let include: [String]
    let exclude: [String]
}

private struct WorkerRedirect: Encodable {
    let to: String
    let status: Int
}

private struct WorkerServerInfo: Encodable {
    let name: String
    let version: String
}
