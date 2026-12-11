internal import Esperluette

@Page(parent: GuidesIndexPage.self)
struct GuideDetailPage: DynamicPage {
    @Store(GuidesStore.self) private var guides

    let document: MarkdownDocument<GuideFrontMatter>

    var route: GuideRoute { GuideRoute(slug: document.slug) }

    var metadata: PageMetadata {
        PageMetadata(
            title: "\(document.frontMatter.title) · Esperluette",
            description: document.frontMatter.summary
        )
    }

    var body: some View {
        let currentIndex = guides.firstIndex { $0.slug == document.slug }
        let previousDoc = currentIndex.flatMap { $0 > 0 ? guides[$0 - 1] : nil }
        let nextDoc = currentIndex.flatMap { $0 + 1 < guides.count ? guides[$0 + 1] : nil }

        SiteShell {
            DocsHeader()
        } content: {
            SiteBreadcrumbs(currentTitle: .verbatim(document.frontMatter.title), classes: .class(DocsTheme.docsCrumbs))
            h1(document.frontMatter.title)
            p(document.frontMatter.summary).class(DocsTheme.docsLede)
            MarkdownView(document.bodyMarkdown, classes: .class(DocsTheme.docsProse))
            if previousDoc != nil || nextDoc != nil {
                nav(classes: .class(DocsTheme.docsPager)) {
                    if let previousDoc {
                        SiteLink(to: GuideRoute(slug: previousDoc.slug)) { "‹ \(previousDoc.frontMatter.title)" }
                    } else {
                        span("")
                    }
                    if let nextDoc {
                        SiteLink(to: GuideRoute(slug: nextDoc.slug)) { "\(nextDoc.frontMatter.title) ›" }
                    }
                }
                .ariaLabel("Pagination")
            }
            DocsFooter()
        }
    }
}
