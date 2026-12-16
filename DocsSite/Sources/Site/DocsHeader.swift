internal import Esperluette

struct DocsHeader: View {
    var body: some View {
        HTMLFlow {
            div(classes: .class(DocsTheme.docsBrandWrap)) {
                SiteBrandLink(
                    mode: .chevronBack,
                    classes: .class(DocsTheme.docsBrand),
                    ariaLabel: "Esperluette",
                    backLabel: .localized(.navBack)
                ) {
                    span("&", classes: .class(DocsTheme.docsMonogram)).ariaHidden(true)
                    span("Esperluette")
                }
                span(DocsURLs.version, classes: .class(DocsTheme.docsVersion))
            }
            nav {
                SiteNavLink(to: GuidesIndexPage.self) { Text(.navGuides) }
                SiteNavLink(to: MarkupShowcasePage.self) { "Components" }
                SiteNavLink(to: ArchitecturePage.self) { Text(.navArchitecture) }
                a("GitHub", href: DocsURLs.repository)
            }
            .ariaLabel(.localized(.a11ySiteNavigation))
        }
    }
}
