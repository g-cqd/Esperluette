internal import AemiDigest
internal import AemiJSON
internal import Foundation

/// Generates static agent discovery documents:
/// - `api/pages.json`, `api/status.json`, `api/openapi.json`
/// - `.well-known/api-catalog` (RFC 9727 `application/linkset+json`)
/// - `.well-known/mcp/server-card.json` (SEP-1649)
/// - `.well-known/agent-skills/index.json` (RFC v0.2.0) + `SKILL.md` files
/// - `.well-known/ai-catalog.json` (ARD / ai-catalog 1.0)
public enum AgentArtifacts {
    public struct Input: Sendable {
        public let siteTitle: String
        public let siteSummary: String
        public let siteHost: String
        public let siteBaseURL: String
        public let pages: [LLMsPageSummary]
        public let config: AgentDiscoveryConfig

        public init(
            siteTitle: String,
            siteSummary: String,
            siteHost: String,
            siteBaseURL: String,
            pages: [LLMsPageSummary],
            config: AgentDiscoveryConfig
        ) {
            self.siteTitle = siteTitle
            self.siteSummary = siteSummary
            self.siteHost = siteHost
            self.siteBaseURL = siteBaseURL
            self.pages = pages
            self.config = config
        }
    }

    public static func render(_ input: Input) throws -> [String: String] {
        let sortedPages = input.pages.sorted { $0.path < $1.path }
        let base = input.siteBaseURL.hasSuffix("/") ? String(input.siteBaseURL.dropLast()) : input.siteBaseURL
        var files: [String: String] = [:]
        files["api/pages.json"] = try renderPagesCatalog(input, base: base, pages: sortedPages)
        files["api/status.json"] = try encodeJSON(
            StatusDocument(status: "ok", host: input.siteHost, pages: sortedPages.count)
        )
        files["api/openapi.json"] = try renderOpenAPI(input, base: base)
        files[".well-known/api-catalog"] = try renderAPICatalog(base: base)
        files[".well-known/mcp/server-card.json"] = try renderMCPServerCard(input, base: base)
        try appendSkills(input, base: base, into: &files)
        files[".well-known/ai-catalog.json"] = try renderAICatalog(input, base: base)
        return files
    }

    private static func renderPagesCatalog(
        _ input: Input,
        base: String,
        pages: [LLMsPageSummary]
    ) throws -> String {
        try encodeJSON(
            PagesCatalog(
                site: input.siteTitle,
                host: input.siteHost,
                baseURL: base,
                pages: pages.map {
                    PageRecord(
                        path: $0.path,
                        title: $0.title,
                        description: $0.description,
                        markdownPath: $0.markdownPath,
                        url: "\(base)\($0.path)",
                        markdownUrl: "\(base)\($0.markdownPath)"
                    )
                }
            )
        )
    }

    private static func renderAPICatalog(base: String) throws -> String {
        try encodeJSON(
            APICatalogDocument(linkset: [
                APILinksetEntry(
                    anchor: "\(base)/api/",
                    serviceDesc: [APILinkTarget(href: "\(base)/api/openapi.json", type: "application/openapi+json")],
                    serviceDoc: [APILinkTarget(href: "\(base)/llms.txt", type: "text/plain")],
                    status: [APILinkTarget(href: "\(base)/api/status.json", type: "application/json")]
                )
            ])
        )
    }

    private static func renderMCPServerCard(_ input: Input, base: String) throws -> String {
        let serverName = input.config.resolvedServerName(host: input.siteHost)
        return try encodeJSON(
            MCPServerCard(
                schema: "https://static.modelcontextprotocol.io/schemas/mcp-server-card/v1.json",
                version: "1.0",
                protocolVersion: "2025-03-26",
                serverInfo: MCPServerInfo(name: serverName, version: input.config.serverVersion),
                description: input.siteSummary,
                transport: MCPTransport(type: "streamable-http", endpoint: "\(base)/mcp"),
                authentication: MCPAuth(required: false),
                capabilities: MCPCapabilities(
                    tools: MCPToolCaps(listChanged: false),
                    resources: MCPResourceCaps(subscribe: false, listChanged: false),
                    prompts: MCPPromptCaps(listChanged: false)
                ),
                tools: defaultMCPToolDescriptors()
            )
        )
    }

    private static func appendSkills(_ input: Input, base: String, into files: inout [String: String]) throws {
        let skills = input.config.resolvedSkills(siteTitle: input.siteTitle, siteBaseURL: base)
        var entries: [AgentSkillIndexEntry] = []
        for skill in skills {
            let relPath = ".well-known/agent-skills/\(skill.name)/SKILL.md"
            files[relPath] = skill.markdown
            let hex = ContentDigest.sha256Hex(Array(skill.markdown.utf8))
            entries.append(
                AgentSkillIndexEntry(
                    name: skill.name,
                    type: "skill-md",
                    description: skill.description,
                    url: "\(base)/\(relPath)",
                    digest: "sha256:\(hex)"
                )
            )
        }
        files[".well-known/agent-skills/index.json"] = try encodeJSON(
            AgentSkillsIndex(
                schema: "https://schemas.agentskills.io/discovery/0.2.0/schema.json",
                skills: entries
            )
        )
    }

    private enum CatalogResource: CaseIterable {
        case mcp
        case api
        case llms

        var urn: String {
            switch self {
                case .mcp: "mcp:site"
                case .api: "api:site"
                case .llms: "docs:llms"
            }
        }

        var suffix: String {
            switch self {
                case .mcp: "MCP Server"
                case .api: "Site API"
                case .llms: "Markdown Index"
            }
        }

        var mediaType: String {
            switch self {
                case .mcp: "application/mcp-server-card+json"
                case .api: "application/openapi+json"
                case .llms: AgentArtifacts.ardMarkdownMediaType
            }
        }

        var relativePath: String {
            switch self {
                case .mcp: "/.well-known/mcp/server-card.json"
                case .api: "/api/openapi.json"
                case .llms: "/llms.txt"
            }
        }

        func queries(for input: Input) -> [String] {
            let title = input.siteTitle
            switch self {
                case .mcp:
                    return input.config.resolvedQueries(
                        input.config.mcpQueries,
                        fallback: [
                            "list all public pages on \(title)",
                            "search content on \(title)",
                            "read a page from \(title) as Markdown"
                        ]
                    )
                case .api:
                    return input.config.resolvedQueries(
                        input.config.apiQueries,
                        fallback: [
                            "fetch the machine-readable page index for \(title)",
                            "check the status endpoint for \(title)"
                        ]
                    )
                case .llms:
                    return input.config.resolvedQueries(
                        input.config.llmsQueries,
                        fallback: [
                            "get an overview and table of contents for \(title)",
                            "find Markdown links for every page on \(title)"
                        ]
                    )
            }
        }

        func makeEntry(for input: Input, base: String) -> AICatalogEntry {
            AICatalogEntry(
                identifier: "urn:air:\(input.siteHost):\(urn)",
                displayName: "\(input.siteTitle) \(suffix)",
                type: mediaType,
                url: "\(base)\(relativePath)",
                representativeQueries: queries(for: input)
            )
        }
    }

    /// ARD 1.0 compliant Markdown discovery media type (requires `profile="urn:air:agent-skills"`).
    static let ardMarkdownMediaType = #"text/markdown; profile="urn:air:agent-skills""#

    private static func renderAICatalog(_ input: Input, base: String) throws -> String {
        let own = CatalogResource.allCases.map { $0.makeEntry(for: input, base: base) }
        let federated = input.config.extraCatalogEntries.map { entry in
            let normalizedType =
                entry.mediaType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "text/markdown"
                ? Self.ardMarkdownMediaType
                : entry.mediaType
            return AICatalogEntry(
                identifier: entry.identifier,
                displayName: entry.displayName,
                type: normalizedType,
                url: entry.url,
                representativeQueries: entry.representativeQueries
            )
        }
        return try encodeJSON(
            AICatalogDocument(
                specVersion: "1.0",
                host: AICatalogHost(displayName: input.siteTitle, identifier: "did:web:\(input.siteHost)"),
                entries: own + federated
            )
        )
    }

    private static func renderOpenAPI(_ input: Input, base: String) throws -> String {
        let okJSON = OpenAPIResponse(description: "JSON response")
        let spec = OpenAPIDocument(
            openapi: "3.1.0",
            info: OpenAPIInfo(
                title: "\(input.siteTitle) API",
                version: input.config.serverVersion,
                description: input.siteSummary
            ),
            servers: [OpenAPIServer(url: base)],
            paths: [
                "/api/pages.json": OpenAPIPathItem(
                    get: OpenAPIOperation(
                        operationId: "listPages",
                        summary: "List all public pages with titles, descriptions, and Markdown twin URLs.",
                        responses: ["200": okJSON]
                    ),
                    post: nil
                ),
                "/api/status.json": OpenAPIPathItem(
                    get: OpenAPIOperation(
                        operationId: "getStatus",
                        summary: "Return static site health status and published page count.",
                        responses: ["200": okJSON]
                    ),
                    post: nil
                ),
                "/mcp": OpenAPIPathItem(
                    get: nil,
                    post: OpenAPIOperation(
                        operationId: "invokeMCP",
                        summary: "Read-only Model Context Protocol (JSON-RPC 2.0 Streamable HTTP) endpoint.",
                        responses: ["200": okJSON]
                    )
                )
            ]
        )
        return try encodeJSON(spec)
    }

    private static func defaultMCPToolDescriptors() -> [MCPToolDescriptor] {
        [
            MCPToolDescriptor(
                name: "list_pages",
                description: "List all public pages on this site with titles, descriptions, and Markdown URLs.",
                inputSchema: MCPInputSchema(type: "object", properties: [:], required: nil, additionalProperties: false)
            ),
            MCPToolDescriptor(
                name: "search_pages",
                description: "Search public pages on this site by keyword across titles, descriptions, and paths.",
                inputSchema: MCPInputSchema(
                    type: "object",
                    properties: ["query": MCPPropertySchema(type: "string", description: "Search keywords")],
                    required: ["query"],
                    additionalProperties: false
                )
            ),
            MCPToolDescriptor(
                name: "read_page",
                description: "Read the Markdown content of a page by its site path (for example '/' or '/cv').",
                inputSchema: MCPInputSchema(
                    type: "object",
                    properties: ["path": MCPPropertySchema(type: "string", description: "Site path starting with '/'")],
                    required: ["path"],
                    additionalProperties: false
                )
            )
        ]
    }

    private static func encodeJSON<T: Encodable>(_ value: T) throws -> String {
        var encoder = AemiJSON.JSONEncoder()
        encoder.options.prettyPrinted = true
        encoder.options.keyOrder = .sorted
        return String(decoding: try encoder.encodeToBytes(value), as: UTF8.self) + "\n"
    }
}
