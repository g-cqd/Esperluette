internal import Esperluette

@Page(parent: GuidesIndexPage.self)
struct GuideDetailPage: DynamicPage {
    @Environment(\.route) private var routeContext
    @Environment(\.rootDirectory) private var assetsRoot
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
        let rendered = MarkdownHTMLRenderer.render(
            document.bodyMarkdown,
            siteHost: routeContext.siteHost,
            assetsRoot: assetsRoot
        )
        let currentIndex = guides.firstIndex { $0.slug == document.slug }
        let previousDoc = currentIndex.flatMap { $0 > 0 ? guides[$0 - 1] : nil }
        let nextDoc = currentIndex.flatMap { $0 + 1 < guides.count ? guides[$0 + 1] : nil }

        DocsLayout(showSidebar: true, headings: rendered.headings) {
            SiteBreadcrumbs(currentTitle: .verbatim(document.frontMatter.title), classes: .class(DocsTheme.docsCrumbs))
            div(classes: .class(DocsTheme.docsPageHead)) {
                span(classes: .class(DocsTheme.docsEyebrow)) {
                    "\(document.frontMatter.category) · "
                    Text(.docsReadMinutes(Int64(rendered.readingMinutes)))
                }
                h1(document.frontMatter.title)
                p(document.frontMatter.summary).class(DocsTheme.docsLede)
            }
            article(classes: .class(DocsTheme.docsProse)) {
                rawHTML(rendered.html, markdownFallback: document.bodyMarkdown)
            }
            if previousDoc != nil || nextDoc != nil {
                nav(classes: .class(DocsTheme.docsPager)) {
                    if let previousDoc {
                        SiteLink(to: GuideRoute(slug: previousDoc.slug), classes: .class(DocsTheme.docsPagerCard)) {
                            span(classes: .class(DocsTheme.docsPagerLabel)) {
                                "← "
                                Text(.docsPrevious)
                            }
                            span(previousDoc.frontMatter.title, classes: .class(DocsTheme.docsPagerTitle))
                        }
                    } else {
                        div {}
                    }
                    if let nextDoc {
                        SiteLink(
                            to: GuideRoute(slug: nextDoc.slug),
                            classes: [DocsTheme.docsPagerCard, DocsTheme.docsPagerNext]
                        ) {
                            span(classes: .class(DocsTheme.docsPagerLabel)) {
                                Text(.docsNext)
                                " →"
                            }
                            span(nextDoc.frontMatter.title, classes: .class(DocsTheme.docsPagerTitle))
                        }
                    }
                }
                .ariaLabel("Pagination")
            }
        }
    }
}
