internal import Esperluette

@Page("/guides", aliases: ["/docs"])
struct GuidesIndexPage: Page {
    @Store(GuidesStore.self) private var guides

    static func navigationTitle(for _: LocaleIdentifier) -> String? { "Guides" }

    var metadata: PageMetadata {
        PageMetadata(title: .metaGuidesTitle, description: .metaGuidesDescription)
    }

    var body: some View {
        let staticGuides = guides.filter { $0.frontMatter.order <= 6 }
        let ampersandGuides = guides.filter { $0.frontMatter.category == "Ampersand" }
        let benchmarkGuides = guides.filter { $0.frontMatter.order >= 10 }

        DocsLayout(showSidebar: true) {
            div(classes: .class(DocsTheme.docsPageHead)) {
                span { Text(.docsEyebrow) }.class(DocsTheme.docsEyebrow)
                h1 { Text(.navGuides) }
                p { Text(.metaGuidesDescription) }.class(DocsTheme.docsLede)
            }
            guideSection(
                id: "static-sites",
                title: "1. Static Sites & Publishing",
                lead:
                    "Start here to build zero-JS sites with typed routing, stores, AemiCSS, localization, and CSP security.",
                items: staticGuides
            )
            if !ampersandGuides.isEmpty {
                guideSection(
                    id: "ampersand",
                    title: "2. Ampersand Live UI",
                    lead:
                        "Add reactive signals, live tables, streaming HTML, permissions, and binary WebSockets when a page needs live state.",
                    items: ampersandGuides
                )
            }
            if !benchmarkGuides.isEmpty {
                guideSection(
                    id: "comparisons",
                    title: "3. Comparisons & Benchmarks",
                    lead: "Measured bundle, latency, and rendering trade-offs against modern JS and server frameworks.",
                    items: benchmarkGuides
                )
            }
        }
    }

    private func guideSection(
        id: String,
        title: String,
        lead: String,
        items: [MarkdownDocument<GuideFrontMatter>]
    ) -> HTMLFlow {
        HTMLFlow {
            section(id: id, classes: .class(DocsTheme.docsSection)) {
                h2(title)
                p(lead).class(DocsTheme.docsLede)
                div(classes: .class(DocsTheme.docsGrid)) {
                    for doc in items {
                        SiteLink(to: GuideRoute(slug: doc.slug), classes: .class(DocsTheme.docsCard)) {
                            span(doc.frontMatter.category, classes: .class(DocsTheme.docsCardEyebrow))
                            span(doc.frontMatter.title, classes: .class(DocsTheme.docsCardTitle))
                            span(doc.frontMatter.summary, classes: .class(DocsTheme.docsCardSummary))
                            span(classes: .class(DocsTheme.docsCardMeta)) {
                                Text(.docsReadMinutes(Int64(doc.readingMinutes)))
                            }
                        }
                    }
                }
            }
        }
    }
}
