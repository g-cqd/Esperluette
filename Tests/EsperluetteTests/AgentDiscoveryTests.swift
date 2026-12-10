import AemiDigest
import Esperluette
import EsperluetteTheme
import Foundation
import Testing

@Page("/")
private struct AgentDemoHomePage {
    var metadata: PageMetadata {
        PageMetadata(title: "Agent Demo", description: "Demo site for agent discovery.")
    }

    var body: some View {
        SiteShell {
            HTMLPhrasing.a(href: "/") { "Agent Demo" }
        } content: {
            HTMLFlow.h1 { "Agent Demo" }
            HTMLFlow.p { "Hello from the agent-ready static site." }
        }
    }
}

@Suite("Agent Discovery, WebMCP & Cloudflare Worker")
struct AgentDiscoveryTests {
    @Test("SiteBuilder emits valid API catalog, MCP Server Card, Agent Skills, ARD, WebMCP, and Worker")
    func fullAgentDiscoveryArtifacts() throws {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("esperluette-agent-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }

        let route = RouteContext(
            siteHost: "demo.example",
            siteBaseURL: "https://demo.example",
            path: "/",
            locale: .english,
            alternateLocales: [.english: "/"]
        )
        let config = SiteBuildConfig(
            title: "Agent Demo",
            summary: "Demo site for agent discovery.",
            siteHost: "demo.example",
            siteBaseURL: "https://demo.example",
            mode: .release,
            hosting: .cloudflarePages,
            redirects: [RedirectRule(from: "/old", to: "/", status: 301)]
        )
        let report = try SiteBuilder.build(
            pages: [SitePageEntry(AgentDemoHomePage(), route: route)],
            config: config,
            outputDirectory: tmp.path
        )
        #expect(!report.hasErrors)

        let requiredFiles = [
            ".well-known/api-catalog",
            ".well-known/mcp/server-card.json",
            ".well-known/agent-skills/index.json",
            ".well-known/agent-skills/site-guide/SKILL.md",
            ".well-known/ai-catalog.json",
            "api/pages.json",
            "api/status.json",
            "api/openapi.json",
            "_routes.json",
            "_worker.js"
        ]
        for file in requiredFiles {
            #expect(report.emittedFiles.contains(file), "Missing \(file)")
        }

        // Verify skip link is omitted from the Markdown twin
        let indexMD = try String(contentsOf: tmp.appendingPathComponent("index.md"), encoding: .utf8)
        #expect(!indexMD.contains("Skip to content"))
        #expect(indexMD.contains("Hello from the agent-ready static site."))

        // Verify Agent Skills index SHA-256 digest matches emitted SKILL.md bytes
        let skillBytes = try Data(
            contentsOf: tmp.appendingPathComponent(".well-known/agent-skills/site-guide/SKILL.md")
        )
        let expectedDigest = "sha256:\(ContentDigest.sha256Hex(Array(skillBytes)))"
        let skillsJSON = try jsonObject(at: tmp.appendingPathComponent(".well-known/agent-skills/index.json"))
        #expect(skillsJSON["$schema"] as? String == "https://schemas.agentskills.io/discovery/0.2.0/schema.json")
        let skills = try #require(skillsJSON["skills"] as? [[String: Any]])
        #expect(skills.count == 1)
        #expect(skills[0]["name"] as? String == "site-guide")
        #expect(skills[0]["type"] as? String == "skill-md")
        #expect(skills[0]["digest"] as? String == expectedDigest)

        // Verify RFC 9727 API Catalog
        let catalogJSON = try jsonObject(at: tmp.appendingPathComponent(".well-known/api-catalog"))
        let linkset = try #require(catalogJSON["linkset"] as? [[String: Any]])
        #expect(linkset.count == 1)
        #expect(linkset[0]["anchor"] as? String == "https://demo.example/api/")
        #expect(
            (linkset[0]["service-desc"] as? [[String: Any]])?.first?["href"] as? String
                == "https://demo.example/api/openapi.json"
        )
        #expect(
            (linkset[0]["status"] as? [[String: Any]])?.first?["href"] as? String
                == "https://demo.example/api/status.json"
        )

        // Verify SEP-1649 MCP Server Card
        let mcpJSON = try jsonObject(at: tmp.appendingPathComponent(".well-known/mcp/server-card.json"))
        let serverInfo = try #require(mcpJSON["serverInfo"] as? [String: Any])
        #expect(serverInfo["name"] as? String == "demo-example")
        let transport = try #require(mcpJSON["transport"] as? [String: Any])
        #expect(transport["endpoint"] as? String == "https://demo.example/mcp")

        // Verify ARD ai-catalog.json
        let ardJSON = try jsonObject(at: tmp.appendingPathComponent(".well-known/ai-catalog.json"))
        #expect(ardJSON["specVersion"] as? String == "1.0")
        let host = try #require(ardJSON["host"] as? [String: Any])
        #expect(host["identifier"] as? String == "did:web:demo.example")
        let entries = try #require(ardJSON["entries"] as? [[String: Any]])
        #expect(entries.count == 3)
        for entry in entries {
            let id = try #require(entry["identifier"] as? String)
            #expect(id.hasPrefix("urn:air:demo.example:"))
            #expect(entry["url"] != nil && entry["data"] == nil)
            let queries = try #require(entry["representativeQueries"] as? [String])
            #expect(queries.count >= 2 && queries.count <= 5)
        }

        // Default features keep WebMCP and pageTransitions disabled (zero executable JS emitted)
        #expect(!report.emittedFiles.contains { $0.hasPrefix("assets/webmcp.") })
        #expect(!report.emittedFiles.contains { $0.hasPrefix("assets/morph.") })
        #expect(!report.emittedFiles.contains { $0.hasPrefix("assets/sticky.") })
        let indexHTML = try String(contentsOf: tmp.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(!indexHTML.contains("<script src="))

        let headers = try String(contentsOf: tmp.appendingPathComponent("_headers"), encoding: .utf8)
        #expect(!headers.contains("script-src 'self'"))
        #expect(headers.contains("script-src 'sha256-"))
        #expect(headers.contains("Link: </.well-known/api-catalog>; rel=\"api-catalog\""))
        #expect(headers.contains("Content-Type: application/linkset+json"))
        #expect(headers.contains("! Cache-Control\n  Cache-Control: public, max-age=86400, must-revalidate"))
        #expect(!headers.contains("max-age=2592000"))

        let robots = try String(contentsOf: tmp.appendingPathComponent("robots.txt"), encoding: .utf8)
        #expect(robots.contains("Agentmap: https://demo.example/.well-known/ai-catalog.json"))

        let worker = try String(contentsOf: tmp.appendingPathComponent("_worker.js"), encoding: .utf8)
        #expect(worker.contains("\"/old\""))
        #expect(worker.contains("x-markdown-tokens"))
        #expect(worker.contains("tools/call"))
    }

    @Test("Opting into SiteFeatures(webMCP: true, pageTransitions: true) emits deferred scripts and script-src 'self'")
    func optInWebMCPFeature() throws {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("esperluette-webmcp-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }

        let route = RouteContext(
            siteHost: "demo.example",
            siteBaseURL: "https://demo.example",
            path: "/",
            locale: .english,
            alternateLocales: [.english: "/"]
        )
        let config = SiteBuildConfig(
            title: "Agent Demo",
            summary: "Demo site for WebMCP and pageTransitions opt-in.",
            siteHost: "demo.example",
            siteBaseURL: "https://demo.example",
            mode: .release,
            hosting: .cloudflarePages,
            features: SiteFeatures(webMCP: true, pageTransitions: true)
        )
        let report = try SiteBuilder.build(
            pages: [SitePageEntry(AgentDemoHomePage(), route: route)],
            config: config,
            outputDirectory: tmp.path
        )
        #expect(!report.hasErrors)

        let webMCPFile = try #require(
            report.emittedFiles.first { $0.hasPrefix("assets/webmcp.") && $0.hasSuffix(".js") }
        )
        let morphFile = try #require(
            report.emittedFiles.first { $0.hasPrefix("assets/morph.") && $0.hasSuffix(".js") }
        )
        let indexHTML = try String(contentsOf: tmp.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(indexHTML.contains("<script src=\"/\(morphFile)\" defer></script>"))
        #expect(indexHTML.contains("<script src=\"/\(webMCPFile)\" defer></script>"))
        let headers = try String(contentsOf: tmp.appendingPathComponent("_headers"), encoding: .utf8)
        #expect(headers.contains("script-src 'self' 'sha256-"))
    }

    private func jsonObject(at url: URL) throws -> [String: Any] {
        let data = try Data(contentsOf: url)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }
}
