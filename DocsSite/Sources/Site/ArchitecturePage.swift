internal import Esperluette

@Page("/architecture", aliases: ["/roadmap"])
struct ArchitecturePage: Page {
    var metadata: PageMetadata {
        PageMetadata(title: .metaArchTitle, description: .metaArchDescription)
    }

    var body: some View {
        SiteShell {
            DocsHeader()
        } content: {
            h1 { Text(.navArchitecture) }
            p { Text(.metaArchDescription) }.class(DocsTheme.docsLede)

            SiteLedgerSection(id: "stack", title: "Pure-Swift Aemi Stack") {
                ul(classes: [DocsTheme.docsList, ThemeClasses.plainList]) {
                    li(classes: .class(DocsTheme.docsRow)) {
                        strong("EsperluetteCore & EsperluetteMacros")
                        span("Page, DynamicPage, RouteContext, DataProvider, SiteStore, @Page, @Component, @Entry.")
                            .class(DocsTheme.docsSummary)
                    }
                    li(classes: .class(DocsTheme.docsRow)) {
                        strong("AemiCSS + AemiHTML + AemiMarkdown + AemiFrontMatter")
                        span("Typed CSS pruning/compaction, WHATWG HTML5 validation, YAML/TOML/JSON front matter.")
                            .class(DocsTheme.docsSummary)
                    }
                    li(classes: .class(DocsTheme.docsRow)) {
                        strong("AemiJSON + AemiHTTP")
                        span("Deterministic JSON encoding/decoding and pure-Swift HTTPClient + HTTPServer.")
                            .class(DocsTheme.docsSummary)
                    }
                }
            }

            SiteLedgerSection(id: "hybrid", title: "Hybrid SSG to Dynamic & SPA Evolution") {
                ul(classes: [DocsTheme.docsList, ThemeClasses.plainList]) {
                    li(classes: .class(DocsTheme.docsRow)) {
                        strong("Tier 1 · Static Shell + Fragment Navigation")
                        span("Sibling HTML/JSON fragments and View Transitions preserving zero-JS fallback.")
                            .class(DocsTheme.docsSummary)
                    }
                    li(classes: .class(DocsTheme.docsRow)) {
                        strong("Tier 2 · Typed @Island Widgets")
                        span("AemiJSON-serialized typed Props, lazy hydration triggers, and route-scoped CSP + SRI.")
                            .class(DocsTheme.docsSummary)
                    }
                    li(classes: .class(DocsTheme.docsRow)) {
                        strong("Tier 3 · Unified AemiHTTP Dynamic Runtime & Edge Actions")
                        span("Per-route RenderPolicy (.static, .dynamic, .isr, .spaShell) sharing Page & DataProvider.")
                            .class(DocsTheme.docsSummary)
                    }
                }
            }

            DocsFooter()
        }
    }
}
