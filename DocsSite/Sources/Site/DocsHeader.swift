internal import Esperluette

struct DocsHeader: View {
    var body: some View {
        HTMLFlow {
            SiteBrandLink(mode: .chevronBack, ariaLabel: "Esperluette", backLabel: .localized(.navBack)) {
                "Esperluette"
            }
            nav {
                SiteNavLink(to: GuidesIndexPage.self) { Text(.navGuides) }
                SiteNavLink(to: ArchitecturePage.self) { Text(.navArchitecture) }
            }
            .ariaLabel(.localized(.a11ySiteNavigation))
        }
    }
}
