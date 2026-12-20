internal import Esperluette

@Page(error: .notFound)
struct NotFoundPage: Page {
    @Environment(\.route) private var route

    private static let routes: [NotFoundRouteItem] = [
        .page(HomePage.self),
        .page(GuidesIndexPage.self),
        .page(ArchitecturePage.self)
    ]

    var metadata: PageMetadata {
        PageMetadata(
            title: .metaNotFoundTitle,
            description: .metaNotFoundDescription,
            scripts: [
                NotFoundPlayground.script(
                    host: route.siteHost,
                    routes: Self.routes,
                    mountPrefix: route.mountPrefix,
                    urlStyle: route.urlStyle
                )
            ]
        )
    }

    var body: some View {
        DocsLayout(showSidebar: false) {
            div(classes: .class(DocsTheme.docsPageHead)) {
                span("HTTP 404", classes: .class(DocsTheme.docsEyebrow))
                h1("404")
                p { Text(.notFoundLede) }.class(DocsTheme.docsLede)
            }
            NotFoundPlayground(host: route.siteHost, routes: Self.routes)
        }
    }
}
