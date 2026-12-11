internal import Esperluette

@Page("/")
struct HomePage: Page {
    enum Anchor: String, PageAnchor {
        case quickstart
        case guides
        case pillars
    }

    @Store(GuidesStore.self) private var guides

    var metadata: PageMetadata {
        PageMetadata(title: .metaHomeTitle, description: .metaHomeDescription)
    }

    var body: some View {
        SiteShell {
            DocsHeader()
        } content: {
            h1("Esperluette")
            p { Text(.homeHeroLede) }.class(DocsTheme.docsLede)

            SiteLedgerSection(anchor: Anchor.quickstart, title: .localized(.homeSecQuickstart)) {
                pre {
                    code("esperluette init my-site --locales en,fr\ncd my-site && esperluette dev")
                }
            }

            SiteLedgerSection(anchor: Anchor.guides, title: .localized(.homeSecGuides)) {
                ul(classes: [DocsTheme.docsList, ThemeClasses.plainList]) {
                    for doc in guides {
                        li(classes: .class(DocsTheme.docsRow)) {
                            SiteLink(to: GuideRoute(slug: doc.slug)) { doc.frontMatter.title }
                            span(doc.frontMatter.summary).class(DocsTheme.docsSummary)
                            span("\(doc.frontMatter.category) · \(doc.readingMinutes) min").class(DocsTheme.docsMeta)
                        }
                    }
                }
            }

            SiteLedgerSection(anchor: Anchor.pillars, title: .localized(.homeSecPillars)) {
                ul(classes: [DocsTheme.docsList, ThemeClasses.plainList]) {
                    li(classes: .class(DocsTheme.docsRow)) {
                        strong("Compile-time routing & navigation")
                        span("@Page, .children, Pages(from:), SiteLink, SiteNavLink, RouteAliasGenerator.")
                            .class(DocsTheme.docsSummary)
                    }
                    li(classes: .class(DocsTheme.docsRow)) {
                        strong("Protocol-first DataProvider & @Store")
                        span("Filesystem, AemiFrontMatter (YAML/TOML/JSON), AemiJSON, and AemiHTTP ETag caching.")
                            .class(DocsTheme.docsSummary)
                    }
                    li(classes: .class(DocsTheme.docsRow)) {
                        strong("Zero-JS default with route-scoped CSP & SRI")
                        span("Strict script-src 'none' globally; opt-in SiteScript scoped per route.")
                            .class(DocsTheme.docsSummary)
                    }
                }
            }

            DocsFooter()
        }
    }
}
