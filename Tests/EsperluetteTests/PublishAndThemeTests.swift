import Esperluette
import EsperluetteCSS
import EsperluetteTheme
import Foundation
import Testing

@Page("/")
private struct DemoHomePage {
    var metadata: PageMetadata {
        PageMetadata(title: "Demo Site", description: "Generic Esperluette demo.")
    }

    var body: some View {
        PageShell {
            Link("Demo", href: "/", classes: [ThemeTokens.brand])
            Element("nav") {
                Link("About", href: "/about")
            }
            .aria("label", "Site")
        } content: {
            Heading(1, "Demo Site")
            LedgerSection(id: "actions", title: "Actions") {
                ActionButton("Get Started", href: "https://swift.org", isPrimary: true)
            }
        }
    }
}

@Page("/about")
private struct DemoAboutPage {
    var metadata: PageMetadata {
        PageMetadata(title: "About", description: "About the demo.")
    }

    var body: some View {
        PageShell {
            Link("Demo", href: "/", classes: [ThemeTokens.brand])
        } content: {
            Heading(1, "About")
            Paragraph("Built with Esperluette.")
        }
    }
}

@Suite("Stage 4 · Publishing, Conformance Audit & Default Theme")
struct PublishAndThemeTests {
    @Test("EsperluetteTheme light and dark palettes pass WCAG 2.1 contrast via AemiColor")
    func themeContrastPassesWCAG() {
        let findings = SiteAuditor.auditContrast(ThemeTokens.contrastPairs)
        #expect(findings.isEmpty)

        let bad = SiteAuditor.auditContrast([
            ContrastPair(name: "bad", foregroundHex: "#aaaaaa", backgroundHex: "#ffffff", minimumWCAGRatio: 4.5)
        ])
        #expect(bad.count == 1)
    }

    @Test("SiteAuditor catches missing h1, missing img width/height, broken internal links, and unsafe external links")
    func auditorDetectsViolations() {
        let hostile = """
            <!doctype html><html><head><title>Bad</title></head><body>
            <img src="/a.png">
            <a href="https://evil.example">Ext</a>
            <a href="/missing">Broken</a>
            </body></html>
            """
        let findings = SiteAuditor.auditHTML(hostile, path: "/bad", siteHost: "example.org", knownPaths: ["/"])
        let rules = Set(findings.map(\.rule))
        #expect(rules.contains("a11y.lang"))
        #expect(rules.contains("a11y.h1Count"))
        #expect(rules.contains("a11y.imgAlt"))
        #expect(rules.contains("mwg.imgDimensions"))
        #expect(rules.contains("security.externalLink"))
        #expect(rules.contains("links.brokenInternal"))
    }

    @Test("SiteBuilder emits HTML, Markdown twins, sitemaps, robots.txt, and llms.txt")
    func fullSiteBuildArtifacts() throws {
        let (tmp, report) = try buildDemoSite()
        defer { try? FileManager.default.removeItem(at: tmp) }
        #expect(!report.hasErrors)
        let expected = [
            "index.html", "index.md", "about/index.html", "about.md",
            "_headers", "_redirects", "sitemap.xml", "sitemap-pages.xml",
            "robots.txt", "llms.txt", "llms-full.txt"
        ]
        for file in expected {
            #expect(report.emittedFiles.contains(file))
        }
        let html = try String(contentsOf: tmp.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(html.contains(#"<link rel="icon" href="/favicon.svg" type="image/svg+xml">"#))
        #expect(html.contains(#"<link rel="icon" href="/favicon.ico" sizes="32x32">"#))
        #expect(html.contains(#"<link rel="apple-touch-icon" href="/apple-touch-icon.png">"#))
        #expect(html.contains(#"<link rel="sitemap" type="application/xml" href="/sitemap.xml">"#))
        #expect(html.contains(#"<link rel="alternate" type="text/markdown" href="/index.md">"#))
        #expect(html.contains("Skip to content"))
    }

    @Test("SiteBuilder emits strict CSP _headers, Content Signals robots.txt, and Speculation Rules")
    func fullSiteBuildHeadersAndSEO() throws {
        let (tmp, _) = try buildDemoSite()
        defer { try? FileManager.default.removeItem(at: tmp) }

        let headers = try String(contentsOf: tmp.appendingPathComponent("_headers"), encoding: .utf8)
        #expect(headers.contains("Content-Security-Policy:"))
        #expect(headers.contains("sha256-"))
        #expect(!headers.contains("script-src 'none' 'sha256-"))
        #expect(headers.contains("X-Robots-Tag: noindex, nofollow, noarchive"))
        #expect(headers.contains("immutable"))

        let robots = try String(contentsOf: tmp.appendingPathComponent("robots.txt"), encoding: .utf8)
        #expect(robots.contains("Content-Signal: search=yes, ai-input=yes, ai-train=no"))
        #expect(robots.contains("Sitemap: https://example.org/sitemap.xml"))

        let indexHTML = try String(contentsOf: tmp.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(indexHTML.contains("speculationrules"))
        #expect(indexHTML.contains(#"target="_blank" rel="noopener noreferrer""#))
    }

    @Test("SiteAuditor flags WCAG 2.5.3 label-in-name mismatches and unlabeled inputs")
    func auditorAccessibilityGates() {
        let badHTML = """
            <!doctype html><html lang="en"><head><title>T</title></head><body>\
            <h1>Title</h1>\
            <section aria-labelledby="s1"><h2 id="s1">Work</h2>\
            <div role="region" aria-label="Work"></div></section>\
            <a href="/about" aria-label="Read full bio">More about me</a>\
            <a href="/archive" aria-label="More writing — all 13 archived articles">More writing</a>\
            <a href="/one">App Store</a><a href="/two">App Store</a>\
            <input type="radio" id="orphan" name="mode">\
            </body></html>
            """
        let findings = SiteAuditor.auditHTML(badHTML, path: "/", siteHost: "example.org")
        let rules = findings.map(\.rule)
        #expect(rules.contains("a11y.labelInName"))
        #expect(rules.contains("a11y.inputLabel"))
        #expect(rules.contains("a11y.uniqueLandmarkNames"))
        #expect(rules.contains("a11y.identicalLinksSamePurpose"))
        #expect(findings.filter { $0.rule == "a11y.labelInName" }.count == 1)
    }

    @Test("ARD catalog emits agent-skills profile for Markdown and flags sparse queries")
    func ardCatalogProfileAndQueryAudit() throws {
        var agentConfig = AgentDiscoveryConfig()
        agentConfig.extraCatalogEntries = [
            AgentCatalogLink(
                identifier: "urn:air:docs.example.org:llms",
                displayName: "Docs llms.txt",
                mediaType: "text/markdown",
                url: "https://docs.example.org/llms.txt",
                representativeQueries: ["single query"]
            )
        ]
        let input = AgentArtifacts.Input(
            siteTitle: "Demo",
            siteSummary: "Summary",
            siteHost: "example.org",
            siteBaseURL: "https://example.org",
            pages: [],
            config: agentConfig
        )
        let files = try AgentArtifacts.render(input)
        let catalog = try #require(files[".well-known/ai-catalog.json"])
        #expect(catalog.contains(#"text/markdown; profile=\"urn:air:agent-skills\""#))
        let warnings = SiteAuditor.auditAgentDiscovery(agentConfig)
        #expect(warnings.contains { $0.rule == "ard.representativeQueries" })
    }

    private func buildDemoSite() throws -> (URL, SiteBuildReport) {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("esperluette-site-\(UUID().uuidString)")
        let homeRoute = RouteContext(
            siteHost: "example.org",
            siteBaseURL: "https://example.org",
            path: "/",
            locale: .english,
            alternateLocales: [.english: "/"]
        )
        let aboutRoute = RouteContext(
            siteHost: "example.org",
            siteBaseURL: "https://example.org",
            path: "/about",
            locale: .english
        )
        let config = SiteBuildConfig(
            title: "Demo Site",
            summary: "Generic Esperluette demo.",
            siteHost: "example.org",
            siteBaseURL: "https://example.org",
            mode: .release,
            baseStyles: ThemeTokens.baseStyleSheet.rules,
            redirects: [RedirectRule(from: "/old", to: "/about", status: 301)],
            precompress: true
        )
        let report = try SiteBuilder.build(
            pages: [
                SitePageEntry(DemoHomePage(), route: homeRoute, section: "pages", lastModified: "2026-12-09"),
                SitePageEntry(DemoAboutPage(), route: aboutRoute, section: "pages", lastModified: "2026-12-09")
            ],
            config: config,
            outputDirectory: tmp.path
        )
        return (tmp, report)
    }
}
