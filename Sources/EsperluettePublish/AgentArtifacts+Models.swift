extension AgentArtifacts {
    struct PagesCatalog: Encodable {
        let site: String
        let host: String
        let baseURL: String
        let pages: [PageRecord]
    }

    struct PageRecord: Encodable {
        let path: String
        let title: String
        let description: String
        let markdownPath: String
        let url: String
        let markdownUrl: String
    }

    struct StatusDocument: Encodable {
        let status: String
        let host: String
        let pages: Int
    }

    struct APICatalogDocument: Encodable {
        let linkset: [APILinksetEntry]
    }

    struct APILinksetEntry: Encodable {
        let anchor: String
        let serviceDesc: [APILinkTarget]
        let serviceDoc: [APILinkTarget]
        let status: [APILinkTarget]

        enum CodingKeys: String, CodingKey {
            case anchor
            case serviceDesc = "service-desc"
            case serviceDoc = "service-doc"
            case status
        }
    }

    struct APILinkTarget: Encodable {
        let href: String
        let type: String
    }

    struct MCPServerCard: Encodable {
        let schema: String
        let version: String
        let protocolVersion: String
        let serverInfo: MCPServerInfo
        let description: String
        let transport: MCPTransport
        let authentication: MCPAuth
        let capabilities: MCPCapabilities
        let tools: [MCPToolDescriptor]

        enum CodingKeys: String, CodingKey {
            case schema = "$schema"
            case version, protocolVersion, serverInfo, description, transport, authentication, capabilities, tools
        }
    }

    struct MCPServerInfo: Encodable {
        let name: String
        let version: String
    }

    struct MCPTransport: Encodable {
        let type: String
        let endpoint: String
    }

    struct MCPAuth: Encodable {
        let required: Bool
    }

    struct MCPCapabilities: Encodable {
        let tools: MCPToolCaps
        let resources: MCPResourceCaps
        let prompts: MCPPromptCaps
    }

    struct MCPToolCaps: Encodable { let listChanged: Bool }
    struct MCPResourceCaps: Encodable {
        let subscribe: Bool
        let listChanged: Bool
    }
    struct MCPPromptCaps: Encodable { let listChanged: Bool }

    struct MCPToolDescriptor: Encodable {
        let name: String
        let description: String
        let inputSchema: MCPInputSchema
    }

    struct MCPInputSchema: Encodable {
        let type: String
        let properties: [String: MCPPropertySchema]
        let required: [String]?
        let additionalProperties: Bool
    }

    struct MCPPropertySchema: Encodable {
        let type: String
        let description: String
    }

    struct AgentSkillsIndex: Encodable {
        let schema: String
        let skills: [AgentSkillIndexEntry]

        enum CodingKeys: String, CodingKey {
            case schema = "$schema"
            case skills
        }
    }

    struct AgentSkillIndexEntry: Encodable {
        let name: String
        let type: String
        let description: String
        let url: String
        let digest: String
    }

    struct AICatalogDocument: Encodable {
        let specVersion: String
        let host: AICatalogHost
        let entries: [AICatalogEntry]
    }

    struct AICatalogHost: Encodable {
        let displayName: String
        let identifier: String
    }

    struct AICatalogEntry: Encodable {
        let identifier: String
        let displayName: String
        let type: String
        let url: String
        let representativeQueries: [String]
    }

    struct OpenAPIDocument: Encodable {
        let openapi: String
        let info: OpenAPIInfo
        let servers: [OpenAPIServer]
        let paths: [String: OpenAPIPathItem]
    }

    struct OpenAPIInfo: Encodable {
        let title: String
        let version: String
        let description: String
    }

    struct OpenAPIServer: Encodable {
        let url: String
    }

    struct OpenAPIPathItem: Encodable {
        let get: OpenAPIOperation?
        let post: OpenAPIOperation?
    }

    struct OpenAPIOperation: Encodable {
        let operationId: String
        let summary: String
        let responses: [String: OpenAPIResponse]
    }

    struct OpenAPIResponse: Encodable {
        let description: String
    }
}
