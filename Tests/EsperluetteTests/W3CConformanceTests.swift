import AemiCSS
import AemiCSSLinter
import AemiHTML
import Esperluette
import Foundation
import Testing

@Suite("W3C HTML5 & CSS Conformance Parity")
struct W3CConformanceTests {
    private static func wrapBody(_ body: String) -> HTMLDocument {
        let html =
            "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><title>Test</title></head><body>\(body)</body></html>"
        return HTMLParser.parse(Array(html.utf8))
    }

    @Test("Flags W3C ARIA 1.2 naming-prohibited aria-label on generic elements")
    func ariaNamingProhibited() {
        let bad = Self.wrapBody(#"<span aria-label="Phone">123</span>"#)
        let badFindings = WHATWGValidator.validate(document: bad, route: "/cv")
        #expect(badFindings.contains { $0.rule == "w3c.aria-naming-prohibited" })

        let good = Self.wrapBody(#"<span role="group" aria-label="Phone">123</span>"#)
        let goodFindings = WHATWGValidator.validate(document: good, route: "/cv")
        #expect(!goodFindings.contains { $0.rule == "w3c.aria-naming-prohibited" })
    }

    @Test("ObfuscatedText emits W3C ARIA 1.2 compliant span with role=group")
    func obfuscatedTextIsW3CValid() {
        var session = RenderSession()
        let route = RouteContext(siteHost: "example.org", siteBaseURL: "https://example.org", path: "/cv")
        let scope = RenderScope(environment: EnvironmentValues(), route: route, mode: .release)
        ObfuscatedText("+49 123 456", ariaLabel: "Phone").renderHTML(into: &session, scope: scope)
        let html = session.html.string
        #expect(html.contains(#"role="group""#))
        #expect(html.contains(#"aria-label="Phone""#))
        #expect(!html.contains("+49"))
        let findings = WHATWGValidator.validate(document: Self.wrapBody(html), route: "/cv")
        #expect(findings.isEmpty)
    }

    @Test("Linked Markdown asset image does not nest <a> or emit <figure> inside <p>")
    func linkedMarkdownAssetImageIsValidHTML5() {
        let md = "[![Banner](asset:assets/banner.png)](https://example.com)"
        let rendered = MarkdownHTMLRenderer.render(md, siteHost: "gcqd.fr", assetsRoot: "/tmp")
        #expect(!rendered.html.contains("<figure"))
        #expect(rendered.html.components(separatedBy: "<a ").count == 2)
        let findings = WHATWGValidator.validate(document: Self.wrapBody(rendered.html), route: "/post")
        #expect(findings.isEmpty, "Unexpected findings: \(findings)")
    }

    @Test("Rejects interactive nesting, duplicate IDs, dangling IDREFs, and obsolete elements")
    func w3cNuErrorClasses() {
        let doc = Self.wrapBody(
            """
            <main><a href="/a"><button type="button">Bad</button></a></main>
            <main><p id="dup">One</p><p id="dup">Two</p><section aria-labelledby="missing"><center>Old</center></section></main>
            """
        )
        let rules = Set(WHATWGValidator.validate(document: doc, route: "/bad").map(\.rule))
        #expect(rules.contains("whatwg.interactive-nesting"))
        #expect(rules.contains("whatwg.single-main"))
        #expect(rules.contains("w3c.duplicate-id"))
        #expect(rules.contains("w3c.dangling-idref"))
        #expect(rules.contains("w3c.obsolete-element"))
    }

    @Test("Protocol-lenient URLs pass SiteAuditor without false broken-link errors")
    func protocolLenientURLsPassAudit() {
        let html = """
            <!doctype html><html lang="en"><head><meta charset="utf-8"><title>Links</title></head><body><main><h1>Links</h1>
            <a href="//cdn.example.com/a" target="_blank" rel="noopener noreferrer">Proto-relative</a>
            <a href=".">Dot</a>
            <a href="/">Root</a>
            <a href="">Empty</a>
            <a href="?q=1">Query</a>
            <a href="#top">Hash</a>
            </main></body></html>
            """
        let findings = SiteAuditor.auditHTML(html, path: "/", siteHost: "example.org", knownPaths: ["/"])
        #expect(findings.isEmpty, "Unexpected findings: \(findings)")
    }

    @Test("ObfuscatedText CSS pseudo-elements survive SiteBuilder with valid CSP hash")
    func obfuscatedTextSurvivesAemiCSSRender() throws {
        struct PhonePage: Page {
            static let routePath = "/cv"
            var metadata: PageMetadata { PageMetadata(title: "CV", description: "CV") }
            var body: some View {
                main {
                    h1("CV")
                    ObfuscatedText("+33 7 61 37 01 07", ariaLabel: "Phone", href: "tel:+33761370107")
                }
            }
        }
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("esperluette-obf-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let route = RouteContext(siteHost: "gcqd.fr", siteBaseURL: "https://gcqd.fr", path: "/cv")
        let config = SiteBuildConfig(
            title: "CV",
            summary: "CV",
            siteHost: "gcqd.fr",
            siteBaseURL: "https://gcqd.fr",
            mode: .release,
            agentDiscovery: AgentDiscoveryConfig { $0.enabled = false }
        )
        let report = try SiteBuilder.build(
            pages: [SitePageEntry(PhonePage(), route: route)],
            config: config,
            outputDirectory: tmp.path
        )
        #expect(!report.hasErrors)
        let html = try String(contentsOf: tmp.appendingPathComponent("cv/index.html"), encoding: .utf8)
        #expect(html.contains(#"<a href="&#x74;&#x65;&#x6c;&#x3a;"#))
        #expect(html.contains(#"class="obf-text""#))
        #expect(html.contains(".obf-text::before{content:"))
        #expect(html.contains(".obf-text::after{content:"))
        #expect(!html.contains("61 37"))
        #expect(!html.contains("6137"))
        // Spaces are emitted as U+00A0 so flex layouts cannot trim the join between the two halves.
        #expect(html.contains(#"\a0 "#))
        #expect(!html.contains(#"\20 "#))
    }

    @Test("ThemeStyleSheet.base passes W3CCSSValidator with zero diagnostics")
    func themeStyleSheetPassesW3CCSSValidator() {
        let css = CSSSerializer.serialize(ThemeStyleSheet.base.flattened())
        let diagnostics = W3CCSSValidator.validate(css)
        #expect(diagnostics.isEmpty, "ThemeStyleSheet W3C CSS diagnostics: \(diagnostics)")
    }
}
