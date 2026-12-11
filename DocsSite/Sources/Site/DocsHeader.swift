internal import Esperluette

struct DocsHeader: View {
    var body: some View {
        header(classes: .class(DocsTheme.docsTopbar)) {
            div(classes: .class(DocsTheme.docsTopbarInner)) {
                div(classes: .class(DocsTheme.docsBrandWrap)) {
                    SiteLink(to: HomePage.self, classes: .class(DocsTheme.docsBrand), ariaLabel: "Esperluette") {
                        span("&", classes: .class(DocsTheme.docsMonogram)).ariaHidden(true)
                        span("Esperluette")
                    }
                    span(DocsURLs.version, classes: .class(DocsTheme.docsVersion))
                }
                nav(classes: .class(DocsTheme.docsTopnav)) {
                    SiteNavLink(to: GuidesIndexPage.self) { Text(.navGuides) }
                    SiteNavLink(to: ArchitecturePage.self) { Text(.navArchitecture) }
                    a("GitHub", href: DocsURLs.repository)
                }
                .ariaLabel(.localized(.a11ySiteNavigation))
            }
        }
    }
}
