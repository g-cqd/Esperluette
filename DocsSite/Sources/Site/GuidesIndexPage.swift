internal import Esperluette

@Page("/guides", aliases: ["/docs"])
struct GuidesIndexPage: Page {
    @Store(GuidesStore.self) private var guides

    static func navigationTitle(for _: LocaleIdentifier) -> String? { "Guides" }

    var metadata: PageMetadata {
        PageMetadata(title: .metaGuidesTitle, description: .metaGuidesDescription)
    }

    var body: some View {
        DocsLayout(showSidebar: true) {
            div(classes: .class(DocsTheme.docsPageHead)) {
                span { Text(.docsEyebrow) }.class(DocsTheme.docsEyebrow)
                h1 { Text(.navGuides) }
                p { Text(.metaGuidesDescription) }.class(DocsTheme.docsLede)
            }
            div(classes: .class(DocsTheme.docsGrid)) {
                for doc in guides {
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
