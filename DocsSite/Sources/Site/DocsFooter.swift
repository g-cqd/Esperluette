internal import Esperluette

struct DocsFooter: View {
    var body: some View {
        footer(classes: .class(DocsTheme.docsFooter)) {
            div(classes: .class(DocsTheme.docsFooterLinks)) {
                SiteLink(to: HomePage.self) { "Esperluette" }
                SiteLink(to: GuidesIndexPage.self) { Text(.navGuides) }
                SiteLink(to: ArchitecturePage.self) { Text(.navArchitecture) }
                a("GitHub", href: DocsURLs.repository)
                a("Aemi Studio", href: DocsURLs.studio)
            }
            div(classes: .class(DocsTheme.docsFooterMeta)) {
                span("Esperluette \(DocsURLs.version) · Swift 6.4")
                SiteLocaleSwitcher.englishFrench(fallback: HomePage.self, frenchFlag: .franceNavy)
            }
        }
    }
}
