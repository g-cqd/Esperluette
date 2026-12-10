internal import Esperluette

struct SiteHeader: View {
    @Environment(\.route) private var route

    var body: some View {
        HTMLFlow {
            a(href: route.href("/")) {
                img(src: "/assets/badge.svg", alt: "", width: 22, height: 22)
                span("Ada Lovelace")
            }
            .class(CardTokens.brandMark)
            nav {
                a("Home", href: route.href("/"))
                    .ariaCurrent(route.isActive("/") ? .page : nil)
                a("About", href: route.href("/about"))
                    .ariaCurrent(route.isActive("/about") ? .page : nil)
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
