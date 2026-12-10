internal import Esperluette

struct SiteHeader: View {
    var body: some View {
        HTMLFlow {
            SiteLink(to: HomePage.self, classes: .class(CardTokens.brandMark)) {
                img(src: "/assets/badge.svg", alt: "", width: 22, height: 22)
                span("Ada Lovelace")
            }
            nav {
                SiteNavLink(to: HomePage.self) { "Home" }
                SiteNavLink(to: AboutPage.self) { "About" }
            }
            .class(CardTokens.navLinks)
            .ariaLabel("Primary")
        }
    }
}

struct SiteFooter: View {
    var body: some View {
        footer {
            span("Built with Esperluette")
            a("GitHub", href: "https://github.com/g-cqd/Esperluette")
        }
        .class(CardTokens.footerBar)
    }
}
