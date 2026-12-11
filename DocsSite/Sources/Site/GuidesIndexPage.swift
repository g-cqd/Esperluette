internal import Esperluette

@Page("/guides", aliases: ["/docs"])
struct GuidesIndexPage: Page {
    @Store(GuidesStore.self) private var guides

    static func navigationTitle(for _: LocaleIdentifier) -> String? { "Guides" }

    var metadata: PageMetadata {
        PageMetadata(title: .metaGuidesTitle, description: .metaGuidesDescription)
    }

    var body: some View {
        SiteShell {
            DocsHeader()
        } content: {
            h1 { Text(.navGuides) }
            p { Text(.metaGuidesDescription) }.class(DocsTheme.docsLede)
            ul(classes: [DocsTheme.docsList, ThemeClasses.plainList]) {
                for doc in guides {
                    li(classes: .class(DocsTheme.docsRow)) {
                        SiteLink(to: GuideRoute(slug: doc.slug)) { doc.frontMatter.title }
                        span(doc.frontMatter.summary).class(DocsTheme.docsSummary)
                        span("\(doc.frontMatter.category) · \(doc.readingMinutes) min").class(DocsTheme.docsMeta)
                    }
                }
            }
            DocsFooter()
        }
    }
}
