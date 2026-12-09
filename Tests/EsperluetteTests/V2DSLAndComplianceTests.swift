internal import AemiCSS
internal import AemiHTML
internal import Esperluette
internal import Foundation
internal import Testing

private struct V2DemoPage: Page {
    static let routePath = "/"
    let locale: LocaleIdentifier

    var metadata: PageMetadata {
        PageMetadata(
            title: "Demo",
            description: "Typed v2 page.",
            jsonLD: [
                JSONLDEncoder.encode(
                    SchemaPerson(
                        name: "Demo Author",
                        jobTitle: "Engineer",
                        url: "https://example.test",
                        email: "mailto:hi@example.test",
                        address: SchemaPostalAddress(locality: "Aachen", country: "DE")
                    )
                )
            ]
        )
    }

    var body: some View {
        SiteShell {
            HTMLFlow.a(href: "/", classes: .class(ThemeClasses.brand)) { "Demo" }
            HTMLFlow.nav(.aria(.label, "Site")) {
                HTMLFlow.a(href: "/about") { Text(localized: "nav.about") }
            }
        } content: {
            HTMLFlow.h1 { "Demo" }
            HTMLFlow.div(id: "metrics", classes: .class(V2Classes.card), .data("kind", "stat")) {
                HTMLFlow.p {
                    Text(1413, format: .number)
                    " "
                    Text(localized: "commits.label")
                }
                HTMLFlow.svg(
                    SVGNode.svg(
                        viewBox: SVGViewBox(width: 100, height: 32),
                        preserveAspectRatio: .stretch,
                        ariaHidden: true
                    ) {
                        if let path = SVGPath.monotoneArea(values: [1, 4, 2, 9, 5]) {
                            SVGNode.path(d: path, fill: "currentColor")
                        }
                    }
                )
            }
            SiteLedgerSection(id: "items", title: .localized("section.items")) {
                HTMLFlow.ul(.role(.list)) {
                    HTMLListItems.li {
                        HTMLFlow.a(href: "https://example.org") { "External" }.rel(.me)
                    }
                }
            }
        }
    }
}

private enum V2Classes {
    static let card = CSSClass("demo-card")
    static let unused = CSSClass("never-used")
}

private var v2Styles: AemiCSS.StyleSheet {
    ThemeStyleSheet.base
        + AemiCSS.StyleSheet {
            .layer(.components) {
                .rule(.class(V2Classes.card)) {
                    .display(.flex)
                        .flexDirection(.column)
                        .gap(.var(ThemeVars.space2))
                        .padding(.rem(1))
                        .border(.px(1), .solid, .var(ThemeVars.rule))
                        .hover {
                            .borderColor(.var(ThemeVars.faint))
                        }
                }
                .rule(.class(V2Classes.unused)) {
                    .display(.grid)
                }
            }
        }
}

@Suite("Esperluette v2 · HTML5 DSL, SVG, FormatStyle, WHATWG & AemiCSS SiteBuilder")
struct V2DSLAndComplianceTests {
    @Test("Builds a full v2 site with typed HTML5 DSL, AemiCSS optimizer, FormatStyle locale, and JSON-LD")
    func endToEndV2Build() throws {
        let xcstrings = """
            {
              "sourceLanguage": "en",
              "version": "1.0",
              "strings": {
                "nav.about": { "localizations": {
                  "en": { "stringUnit": { "state": "translated", "value": "About" } },
                  "fr": { "stringUnit": { "state": "translated", "value": "À propos" } }
                }},
                "commits.label": { "localizations": {
                  "en": { "stringUnit": { "state": "translated", "value": "commits" } },
                  "fr": { "stringUnit": { "state": "translated", "value": "commits" } }
                }},
                "section.items": { "localizations": {
                  "en": { "stringUnit": { "state": "translated", "value": "Items" } },
                  "fr": { "stringUnit": { "state": "translated", "value": "Éléments" } }
                }}
              }
            }
            """
        let catalog = try StringCatalog.decode(from: Array(xcstrings.utf8))
        var registry = StringCatalogRegistry()
        registry.register(catalog)
        var env = EnvironmentValues()
        env.stringCatalogs = registry

        let enRoute = RouteContext(
            siteHost: "example.test",
            siteBaseURL: "https://example.test",
            path: "/",
            locale: .english,
            alternateLocales: [.english: "/", .french: "/fr/"]
        )
        let frRoute = RouteContext(
            siteHost: "example.test",
            siteBaseURL: "https://example.test",
            path: "/fr/",
            locale: .french,
            alternateLocales: [.english: "/", .french: "/fr/"]
        )

        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("esp-v2-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }

        let config = SiteBuildConfig(
            title: "Demo",
            summary: "Typed v2 site",
            siteHost: "example.test",
            siteBaseURL: "https://example.test",
            mode: .release,
            hosting: .cloudflarePages,
            styleSheet: v2Styles,
            environment: env,
            additionalKnownPaths: ["/about"]
        )
        let report = try SiteBuilder.build(
            pages: [
                SitePageEntry(V2DemoPage(locale: .english), route: enRoute),
                SitePageEntry(V2DemoPage(locale: .french), route: frRoute)
            ],
            config: config,
            outputDirectory: tmp.path
        )

        #expect(!report.hasErrors)
        #expect(report.cssStats != nil)
        #expect((report.cssStats?.prunedRuleCount ?? 0) >= 1)
        // Cloudflare Pages hosting does not emit redundant .gz/.br/.zst siblings
        #expect(!FileManager.default.fileExists(atPath: tmp.appendingPathComponent("index.html.gz").path))

        let enHTML = try String(contentsOf: tmp.appendingPathComponent("index.html"), encoding: .utf8)
        let frHTML = try String(contentsOf: tmp.appendingPathComponent("fr/index.html"), encoding: .utf8)
        #expect(enHTML.contains("data-kind=\"stat\""))
        #expect(enHTML.contains("1,413"))
        #expect(frHTML.contains("À propos"))
        #expect(enHTML.contains("rel=\"me noopener noreferrer\""))
        #expect(enHTML.contains("application/ld+json"))
        #expect(enHTML.contains("<svg"))
        #expect(!enHTML.contains("never-used"))
    }

    @Test(
        "WHATWGValidator enforces W3C Nu HTML Checker rules (nesting, duplicate IDs, dangling idref, obsolete tags, picture order, datetime)"
    )
    func whatwgValidatorCatchesViolations() {
        let bad = """
            <!doctype html><html><head></head><body>
            <main id="dup"><main id="dup"><p><div>Block in p</div></p></main></main>
            <section aria-labelledby="missing-heading">
              <ul><div>Not an li</div></ul>
              <dl><p>Not dt or dd</p></dl>
              <a href="/" aria-hidden="true"><span style="color:red"><button>Nested interactive</button></span></a>
              <header><footer>Nested landmark</footer></header>
              <center>Obsolete</center>
              <picture><img src="/a.jpg" alt="ok"><source srcset="/a.webp"></picture>
              <time datetime="not-a-date">Yesterday</time>
            </section>
            </body></html>
            """
        let doc = HTMLParser.parse(Array(bad.utf8))
        let findings = WHATWGValidator.validate(document: doc, route: "/bad")
        let rules = Set(findings.map(\.rule))
        #expect(rules.contains("w3c.html-lang"))
        #expect(rules.contains("w3c.head-title"))
        #expect(rules.contains("w3c.meta-charset"))
        #expect(rules.contains("w3c.duplicate-id"))
        #expect(rules.contains("w3c.dangling-idref"))
        #expect(rules.contains("w3c.aria-hidden-focusable"))
        #expect(rules.contains("w3c.obsolete-element"))
        #expect(rules.contains("w3c.picture-order"))
        #expect(rules.contains("w3c.invalid-datetime"))
        #expect(rules.contains("whatwg.single-main"))
        #expect(rules.contains("whatwg.list-child"))
        #expect(rules.contains("whatwg.dl-child"))
        #expect(rules.contains("whatwg.interactive-nesting"))
        #expect(rules.contains("whatwg.landmark-nesting"))
        #expect(rules.contains("csp.no-inline-style"))
    }

    @Test("Protocol-lenient URLs (//host, ., /, empty) follow HTML5 & external-link semantics")
    func protocolLenientURLs() {
        #expect(Link<Text>.isExternal(href: "//other.example/path", siteHost: "gcqd.fr"))
        #expect(!Link<Text>.isExternal(href: "//gcqd.fr/cv", siteHost: "gcqd.fr"))
        #expect(!Link<Text>.isExternal(href: ".", siteHost: "gcqd.fr"))
        #expect(!Link<Text>.isExternal(href: "/", siteHost: "gcqd.fr"))
        #expect(!Link<Text>.isExternal(href: "", siteHost: "gcqd.fr"))

        let html = """
            <!doctype html><html lang="en"><head><meta charset="utf-8"><title>URLs</title></head><body>
            <main><h1>URLs</h1>
              <a href="">Self</a>
              <a href=".">Dot</a>
              <a href="/">Root</a>
              <a href="/?lang=en#top">Query</a>
              <a href="//other.example/x" target="_blank" rel="noopener noreferrer">ProtoRel</a>
            </main></body></html>
            """
        let findings = SiteAuditor.auditHTML(html, path: "/", siteHost: "gcqd.fr", knownPaths: ["/"])
        #expect(findings.isEmpty)
    }

    @Test("JSONLDEncoder escapes </script> breakouts safely")
    func jsonLDEscapesScriptBreakout() {
        let entity = SchemaBlogPosting(
            headline: "Breaking </script><script>alert(1)</script>",
            description: "Safe",
            datePublished: "2026-01-01",
            inLanguage: "en",
            url: "https://example.test/post",
            author: .person(name: "A")
        )
        let json = JSONLDEncoder.encode(entity)
        #expect(!json.contains("</script"))
        #expect(json.contains("<\\/script"))
    }
}
