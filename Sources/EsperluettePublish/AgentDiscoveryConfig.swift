/// One published skill entry for `/.well-known/agent-skills/index.json` (RFC v0.2.0).
public struct AgentSkillSpec: Sendable, Hashable {
    /// Lowercase alphanumeric and hyphen identifier (e.g. `"site-navigation"`).
    public let name: String
    /// Concise summary of what the skill helps an agent do.
    public let description: String
    /// Full Markdown contents written to `/.well-known/agent-skills/<name>/SKILL.md`.
    public let markdown: String

    public init(name: String, description: String, markdown: String) {
        self.name = name
        self.description = description
        self.markdown = markdown
    }
}

/// An external or federated capability entry appended to `/.well-known/ai-catalog.json` (ARD 1.0).
public struct AgentCatalogLink: Sendable, Hashable {
    public let identifier: String
    public let displayName: String
    public let mediaType: String
    public let url: String
    public let representativeQueries: [String]

    public init(
        identifier: String,
        displayName: String,
        mediaType: String,
        url: String,
        representativeQueries: [String]
    ) {
        self.identifier = identifier
        self.displayName = displayName
        self.mediaType = mediaType
        self.url = url
        self.representativeQueries = representativeQueries
    }
}

/// Configuration for agent discovery artifacts emitted during site builds:
/// - `/.well-known/api-catalog` (RFC 9727) + `/api/openapi.json`, `/api/pages.json`, `/api/status.json`
/// - `/.well-known/mcp/server-card.json` (SEP-1649) + read-only `/mcp` JSON-RPC endpoint
/// - `/.well-known/agent-skills/index.json` (RFC v0.2.0) + `SKILL.md` files with SHA-256 digests
/// - `/.well-known/ai-catalog.json` (ARD / ai-catalog 1.0) + `robots.txt` `Agentmap`
/// - `/assets/webmcp.<hash>.js` (WebMCP `document.modelContext.registerTool`)
/// - Cloudflare Pages `_worker.js` + `_routes.json` for `Accept: text/markdown` negotiation & `/mcp`
public struct AgentDiscoveryConfig: Sendable, Hashable {
    public var enabled = true
    public var serverName: String?
    public var serverVersion = "1.0.0"
    public var skills: [AgentSkillSpec] = []
    public var mcpQueries: [String] = []
    public var apiQueries: [String] = []
    public var llmsQueries: [String] = []
    public var extraCatalogEntries: [AgentCatalogLink] = []
    public var emitCloudflareWorker = true
    public var emitWebMCP = false

    public init(_ configure: (inout Self) -> Void = { _ in }) {
        configure(&self)
    }

    func resolvedServerName(host: String) -> String {
        if let serverName, !serverName.isEmpty { return serverName }
        return String(host.map { $0 == "." ? "-" : $0 })
    }

    func resolvedSkills(siteTitle: String, siteBaseURL: String) -> [AgentSkillSpec] {
        if !skills.isEmpty { return skills }
        return [
            AgentSkillSpec(
                name: "site-guide",
                description: "Read pages from \(siteTitle) as Markdown or query its read-only MCP endpoint.",
                markdown: """
                    ---
                    name: site-guide
                    description: Read pages from \(siteTitle) as Markdown or query its read-only MCP endpoint.
                    ---

                    # \(siteTitle) Agent Guide

                    ## Markdown Content Negotiation

                    Request any page URL with `Accept: text/markdown` to receive the clean Markdown twin with an `x-markdown-tokens` header:

                    ```http
                    GET \(siteBaseURL)/ HTTP/2
                    Accept: text/markdown
                    ```

                    ## Page Index & Documentation

                    - Site summary index: `\(siteBaseURL)/llms.txt`
                    - Full Markdown bundle: `\(siteBaseURL)/llms-full.txt`
                    - Machine-readable page catalog: `\(siteBaseURL)/api/pages.json`
                    - OpenAPI specification: `\(siteBaseURL)/api/openapi.json`

                    ## Read-Only MCP Endpoint

                    Send JSON-RPC 2.0 requests to `\(siteBaseURL)/mcp` (`list_pages`, `search_pages`, `read_page`).
                    """
                        + "\n"
            )
        ]
    }

    func resolvedQueries(_ custom: [String], fallback: [String]) -> [String] {
        custom.count >= 2 ? Array(custom.prefix(5)) : fallback
    }
}
