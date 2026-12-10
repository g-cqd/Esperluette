internal import Esperluette

@main
struct PersonalCardSite: Site {
    var configuration: SiteConfiguration {
        SiteConfiguration(
            title: "Ada Lovelace",
            summary: "Personal website demonstrating multi-page routing, @Environment, and typed AemiCSS.",
            host: "card.example.com",
            styleSheet: CardTheme.styleSheet
        )
    }

    func routes(in _: SiteBuildContext) throws -> [SitePageEntry] {
        HomePage()
        AboutPage()
        NotFoundPage()
    }
}

@Page("/")
struct HomePage {
    var metadata: PageMetadata {
        PageMetadata(title: "Ada Lovelace", description: "Notes on computing and analytical engines.")
    }

    var body: some View {
        SiteShell {
            SiteHeader()
        } content: {
            h1("Ada Lovelace")
            p("Mathematician and writer working on symbolic computation and clear interfaces.")
                .class(CardTokens.lede)

            SiteLedgerSection(id: "selected-work", title: "Selected Work") {
                ul {
                    li {
                        a("Note G — Bernoulli Numbers", href: "/about")
                        span("1843").class(CardTokens.rowMeta)
                    }
                    .class(CardTokens.rowItem)
                    li {
                        a("Analytical Engine Sketch", href: "/about")
                        span("1842").class(CardTokens.rowMeta)
                    }
                    .class(CardTokens.rowItem)
                }
                .class(CardTokens.rowList, ThemeClasses.plainList)
            }
            SiteFooter()
        }
    }
}

@Page("/about")
struct AboutPage {
    var metadata: PageMetadata {
        PageMetadata(title: "About · Ada Lovelace", description: "Background and contact details.")
    }

    var body: some View {
        SiteShell {
            SiteHeader()
        } content: {
            h1("About")
            p(
                "Every CSS rule on this site is typed in Swift via AemiCSS, pruned to what is rendered, and compacted in release builds."
            )
            .class(CardTokens.lede)
            p {
                a("Back home", href: "/")
            }
            SiteFooter()
        }
    }
}

@Page("/404.html", localized: false, section: "error")
struct NotFoundPage {
    var metadata: PageMetadata {
        PageMetadata(title: "404 · Ada Lovelace", description: "Page not found.")
    }

    var body: some View {
        SiteShell {
            SiteHeader()
        } content: {
            h1("404")
            p("That page could not be found.").class(CardTokens.lede)
            p { a("Return home", href: "/") }
            SiteFooter()
        }
    }
}
